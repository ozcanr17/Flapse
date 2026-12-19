import AVFoundation
import CoreImage
import Foundation
import UIKit

/// Video kategorisi projeler için `TimelapseComposing` implementasyonu: hizalama
/// yapılmaz, klipler zaman sırasına göre sert kesmeyle (hard-cut) birleştirilir.
/// Studio'nun diğer seçenekleri (hız, müzik, tarih damgası/not, en-boy oranı, outro)
/// `TimelapseComposer`'daki aynı `TimelapseExportSettings` üzerinden korunur.
private struct Segment {
    let timeRange: CMTimeRange
    let naturalSize: CGSize
    let preferredTransform: CGAffineTransform
    let capturedAt: Date?
}

struct VideoClipComposer: TimelapseComposing {

    func makeVideo(
        from frames: [TimelapseFrame],
        settings: TimelapseExportSettings,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        let clips = frames.filter { $0.videoFileURL != nil }
        guard !clips.isEmpty else { throw TimelapseComposerError.notEnoughFrames }
        let outroAssets = await TimelapseComposer.outroAssets(days: TimelapseComposer.journeyDays(in: clips))

        onProgress(0.05)

        let composition = AVMutableComposition()
        guard
            let compVideo = composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
            let compAudio = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw TimelapseComposerError.writerFailed }

        var segments: [Segment] = []

        for frame in clips {
            guard let url = frame.videoFileURL else { continue }
            let asset = AVURLAsset(url: url)
            guard let videoTrack = try await asset.loadTracks(withMediaType: .video).first else { continue }
            let duration = try await asset.load(.duration)
            guard duration.seconds > 0 else { continue }
            let range = CMTimeRange(start: .zero, duration: duration)
            let start = composition.duration

            try compVideo.insertTimeRange(range, of: videoTrack, at: start)
            if settings.keepsClipAudio,
               let audioTrack = try await asset.loadTracks(withMediaType: .audio).first {
                try? compAudio.insertTimeRange(range, of: audioTrack, at: start)
            }

            let naturalSize = try await videoTrack.load(.naturalSize)
            let preferredTransform = try await videoTrack.load(.preferredTransform)
            segments.append(Segment(
                timeRange: CMTimeRange(start: start, duration: duration),
                naturalSize: naturalSize,
                preferredTransform: preferredTransform,
                capturedAt: frame.capturedAt
            ))
        }
        guard !segments.isEmpty else { throw TimelapseComposerError.notEnoughFrames }
        if compAudio.segments.isEmpty, settings.soundtrackURL == nil {
            composition.removeTrack(compAudio)
        }

        onProgress(0.25)

        // Hız: `framesPerSecond` fotoğraf modunda "kare başına süre" taşıyıcısıdır;
        // burada normal (4) referans alınarak oynatma hızı çarpanına çevrilir.
        let speedMultiplier = max(0.1, Double(settings.framesPerSecond) / 4.0)
        let clipsRange = CMTimeRange(start: .zero, duration: composition.duration)
        var scaledSegments = segments
        if speedMultiplier != 1 {
            let scaledDuration = CMTimeMultiplyByFloat64(clipsRange.duration, multiplier: 1.0 / speedMultiplier)
            composition.scaleTimeRange(clipsRange, toDuration: scaledDuration)
            let factor = scaledDuration.seconds / max(clipsRange.duration.seconds, 0.0001)
            scaledSegments = segments.map { segment in
                let scaledStart = CMTimeMultiplyByFloat64(segment.timeRange.start, multiplier: factor)
                let scaledDur = CMTimeMultiplyByFloat64(segment.timeRange.duration, multiplier: factor)
                return Segment(
                    timeRange: CMTimeRange(start: scaledStart, duration: scaledDur),
                    naturalSize: segment.naturalSize,
                    preferredTransform: segment.preferredTransform,
                    capturedAt: segment.capturedAt
                )
            }
        }
        let clipsEnd = composition.duration

        // Outro: fotoğraf modundaki aynı görsel kartı, ayrı bir sessiz video segmenti
        // olarak sona eklenir.
        let outroURL = try? await Self.makeOutroClip(assets: outroAssets, renderSize: settings.renderSize)
        defer { if let outroURL { try? FileManager.default.removeItem(at: outroURL) } }
        if let outroURL {
            let outroAsset = AVURLAsset(url: outroURL)
            if let outroTrack = try? await outroAsset.loadTracks(withMediaType: .video).first {
                let outroDuration = try await outroAsset.load(.duration)
                try? compVideo.insertTimeRange(CMTimeRange(start: .zero, duration: outroDuration), of: outroTrack, at: clipsEnd)
            }
        }
        let totalDuration = composition.duration

        onProgress(0.5)

        let videoComposition = AVMutableVideoComposition()
        videoComposition.renderSize = settings.renderSize
        videoComposition.frameDuration = CMTime(value: 1, timescale: 30)

        let overlay = settings.overlay
        let drawsMark = settings.includesWatermark || overlay.showAppMark
        let drawsLabels = drawsMark || overlay.showDate || !overlay.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let canvas = settings.renderSize
        let dateFormatter = TimelapseComposer.makeDateFormatter(locale: outroAssets.locale)
        var datePlates: [String: CIImage] = [:]
        let notePlate = TimelapseComposer.overlayLabel(overlay.note, canvas: canvas, corner: overlay.notePosition)
            .flatMap { Self.makePlate($0, canvas: canvas, fill: TimelapseComposer.overlayLabelFill) }
        let appMarkPlate = drawsMark ? Self.makePlate(
            TimelapseComposer.appMark(canvas: canvas, margin: canvas.width * 0.03, fontSize: canvas.height * 0.022),
            canvas: canvas,
            fill: UIColor.black.withAlphaComponent(0.68)
        ) : nil
        if drawsLabels {
            videoComposition.customVideoCompositorClass = VideoLabelCompositor.self
        }
        func instruction(range: CMTimeRange, transform: CGAffineTransform,
                         labels: [CIImage], sourceSize: CGSize) -> AVVideoCompositionInstructionProtocol {
            if drawsLabels {
                return VideoLabelInstruction(trackID: compVideo.trackID, timeRange: range,
                                             transform: transform, sourceSize: sourceSize, labels: labels)
            }
            let instruction = AVMutableVideoCompositionInstruction()
            instruction.timeRange = range
            let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: compVideo)
            layer.setTransform(transform, at: range.start)
            instruction.layerInstructions = [layer]
            return instruction
        }

        var instructions: [AVVideoCompositionInstructionProtocol] = []
        for segment in scaledSegments {
            let transform = Self.fillTransform(
                naturalSize: segment.naturalSize,
                preferredTransform: segment.preferredTransform,
                renderSize: canvas
            )
            var labels = [notePlate, appMarkPlate].compactMap { $0 }
            if overlay.showDate, let date = segment.capturedAt {
                let label = dateFormatter.string(from: date)
                if let cached = datePlates[label] {
                    labels.append(cached)
                } else if let layout = TimelapseComposer.overlayLabel(label, canvas: canvas, corner: overlay.datePosition),
                          let plate = Self.makePlate(layout, canvas: canvas, fill: TimelapseComposer.overlayLabelFill) {
                    datePlates[label] = plate
                    labels.append(plate)
                }
            }
            instructions.append(instruction(range: segment.timeRange, transform: transform,
                                            labels: labels, sourceSize: segment.naturalSize))
        }
        if clipsEnd < totalDuration {
            instructions.append(instruction(range: CMTimeRange(start: clipsEnd, end: totalDuration),
                                            transform: .identity, labels: [], sourceSize: canvas))
        }
        videoComposition.instructions = instructions

        onProgress(0.6)

        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("video-timelapse-\(UUID().uuidString)")
            .appendingPathExtension("mp4")

        guard let export = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetHighestQuality) else {
            throw TimelapseComposerError.writerFailed
        }
        export.outputURL = outputURL
        export.outputFileType = .mp4
        export.videoComposition = videoComposition
        if let soundtrackURL = settings.soundtrackURL,
           let mix = try? await Self.makeAudioMix(
               compositionAudioTrack: compAudio,
               musicURL: soundtrackURL,
               totalDuration: totalDuration,
               startOffset: settings.soundtrackStartTime
           ) {
            export.audioMix = mix
        }

        try await export.export(to: outputURL, as: .mp4)
        onProgress(1)
        return outputURL
    }

    /// Klibin doğal boyutunu ve yönünü hesaba katarak hedef tuvali dolduran
    /// (kırparak, taşan kısmı budayarak) dönüşüm — hizalama yapılmaz, yalnızca
    /// kadrajı kayıpsız doldurur.
    private static func fillTransform(
        naturalSize: CGSize,
        preferredTransform: CGAffineTransform,
        renderSize: CGSize
    ) -> CGAffineTransform {
        let transformedRect = CGRect(origin: .zero, size: naturalSize).applying(preferredTransform)
        let visualSize = CGSize(width: abs(transformedRect.width), height: abs(transformedRect.height))
        guard visualSize.width > 0, visualSize.height > 0 else { return preferredTransform }
        let scale = max(renderSize.width / visualSize.width, renderSize.height / visualSize.height)
        let scaledWidth = visualSize.width * scale
        let scaledHeight = visualSize.height * scale
        let tx = (renderSize.width - scaledWidth) / 2 - transformedRect.minX * scale
        let ty = (renderSize.height - scaledHeight) / 2 - transformedRect.minY * scale
        return preferredTransform
            .concatenating(CGAffineTransform(scaleX: scale, y: scale))
            .concatenating(CGAffineTransform(translationX: tx, y: ty))
    }

    private static func makeOutroClip(
        assets: TimelapseComposer.OutroAssets,
        renderSize: CGSize
    ) async throws -> URL {
        try await Task.detached(priority: .userInitiated) {
            try writeOutroClip(assets: assets, renderSize: renderSize)
        }.value
    }

    /// `DispatchSemaphore.wait()` senkron bir çağrıdır; Swift 6'da async gövde
    /// içinde uyarı vermemesi için ayrı, senkron bir fonksiyona alınıyor
    /// (fotoğraf modundaki `TimelapseComposer.render` ile aynı desen).
    private static func writeOutroClip(
        assets: TimelapseComposer.OutroAssets,
        renderSize: CGSize
    ) throws -> URL {
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("video-outro-\(UUID().uuidString)")
            .appendingPathExtension("mp4")
        let width = Int(renderSize.width)
        let height = Int(renderSize.height)

        let writer = try AVAssetWriter(outputURL: outputURL, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height
        ])
        input.expectsMediaDataInRealTime = false
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height
            ]
        )
        writer.add(input)
        guard writer.startWriting() else { throw TimelapseComposerError.writerFailed }
        writer.startSession(atSourceTime: .zero)

        let outputFPS: Int32 = 30
        let outroFrames = Int(Double(outputFPS) * TimelapseComposer.outroDuration)
        let base = UIImage(color: assets.canvas, size: renderSize) ?? UIImage()
        var presentationIndex: Int64 = 0
        for step in 0..<outroFrames {
            let t = CGFloat(step) / CGFloat(max(1, outroFrames - 1))
            guard let frame = TimelapseComposer.outroFrame(base: base, t: t, assets: assets, size: renderSize) else { continue }
            while !input.isReadyForMoreMediaData { usleep(3000) }
            let buffer = try TimelapseComposer.pixelBuffer(for: frame, adaptor: adaptor, width: width, height: height)
            let time = CMTime(value: presentationIndex, timescale: outputFPS)
            guard adaptor.append(buffer, withPresentationTime: time) else { throw TimelapseComposerError.writerFailed }
            presentationIndex += 1
        }
        input.markAsFinished()
        let finished = DispatchSemaphore(value: 0)
        writer.finishWriting { finished.signal() }
        finished.wait()
        guard writer.status == .completed else { throw TimelapseComposerError.writerFailed }
        return outputURL
    }

    private static func makeAudioMix(
        compositionAudioTrack: AVMutableCompositionTrack,
        musicURL: URL,
        totalDuration: CMTime,
        startOffset: Double
    ) async throws -> AVMutableAudioMix? {
        // Müziği aynı kompozisyona ikinci bir ses parçası olarak ekliyoruz — klip
        // sesini KORUYORUZ, müzik altına düşük seviyede karışan bir altyapı olur.
        guard let composition = compositionAudioTrack.asset as? AVMutableComposition else { return nil }
        guard let compMusic = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid) else { return nil }
        let musicAsset = AVURLAsset(url: musicURL)
        guard let musicTrack = try await musicAsset.loadTracks(withMediaType: .audio).first else { return nil }
        let musicDuration = try await musicAsset.load(.duration)
        guard musicDuration.seconds > 0 else { return nil }

        // Kullanıcı bir başlangıç noktası seçtiyse ilk tur oradan başlar; parça
        // sonuna ulaşınca sonraki turlar baştan normal şekilde devam eder
        // (SoundtrackMuxer.mux ile aynı desen).
        let clampedOffset = max(0, min(startOffset, max(0, musicDuration.seconds - 0.1)))
        var sourcePosition = CMTime(seconds: clampedOffset, preferredTimescale: musicDuration.timescale)
        var cursor = CMTime.zero
        while cursor < totalDuration {
            let remaining = totalDuration - cursor
            let remainingSource = musicDuration - sourcePosition
            let chunk = min(remaining, remainingSource)
            guard chunk > .zero else { break }
            try compMusic.insertTimeRange(CMTimeRange(start: sourcePosition, duration: chunk), of: musicTrack, at: cursor)
            cursor = cursor + chunk
            sourcePosition = .zero
        }

        let mix = AVMutableAudioMix()
        let originalParams = AVMutableAudioMixInputParameters(track: compositionAudioTrack)
        originalParams.setVolume(1, at: .zero)

        let musicParams = AVMutableAudioMixInputParameters(track: compMusic)
        musicParams.setVolume(0.35, at: .zero)
        let fadeDuration = CMTime(seconds: SoundtrackMuxer.fadeDuration(for: totalDuration.seconds), preferredTimescale: 600)
        let fadeStart = max(.zero, totalDuration - fadeDuration)
        musicParams.setVolumeRamp(fromStartVolume: 0.35, toEndVolume: 0, timeRange: CMTimeRange(start: fadeStart, duration: fadeDuration))

        mix.inputParameters = [originalParams, musicParams]
        return mix
    }

    private static func makePlate(
        _ label: (text: NSAttributedString, frame: CGRect, background: CGRect, radius: CGFloat),
        canvas: CGSize,
        fill: UIColor
    ) -> CIImage? {
        let bounds = label.background.integral
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: bounds.size, format: format).image { context in
            context.cgContext.translateBy(x: -bounds.minX, y: -bounds.minY)
            fill.setFill()
            UIBezierPath(roundedRect: label.background, cornerRadius: label.radius).fill()
            label.text.draw(in: label.frame)
        }
        return image.cgImage.map {
            CIImage(cgImage: $0).transformed(by: CGAffineTransform(translationX: bounds.minX, y: canvas.height - bounds.maxY))
        }
    }
}

private final class VideoLabelInstruction: NSObject, AVVideoCompositionInstructionProtocol, @unchecked Sendable {
    let timeRange: CMTimeRange
    let trackID: CMPersistentTrackID
    let transform: CGAffineTransform
    let sourceSize: CGSize
    let labels: [CIImage]
    let enablePostProcessing = true
    let containsTweening = false
    let passthroughTrackID = kCMPersistentTrackID_Invalid
    var requiredSourceTrackIDs: [NSValue]? { [NSNumber(value: trackID)] }

    init(trackID: CMPersistentTrackID, timeRange: CMTimeRange, transform: CGAffineTransform,
         sourceSize: CGSize, labels: [CIImage]) {
        self.trackID = trackID
        self.timeRange = timeRange
        self.transform = transform
        self.sourceSize = sourceSize
        self.labels = labels
    }
}

final class VideoLabelCompositor: NSObject, AVVideoCompositing, Sendable {
    private let context = CIContext(options: [.cacheIntermediates: false])
    var sourcePixelBufferAttributes: [String: any Sendable]? { requiredPixelBufferAttributesForRenderContext }
    var requiredPixelBufferAttributesForRenderContext: [String: any Sendable] {
        [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
    }

    func renderContextChanged(_ newRenderContext: AVVideoCompositionRenderContext) {}

    func startRequest(_ request: AVAsynchronousVideoCompositionRequest) {
        guard let instruction = request.videoCompositionInstruction as? VideoLabelInstruction,
              let source = request.sourceFrame(byTrackID: instruction.trackID),
              let output = request.renderContext.newPixelBuffer() else {
            request.finish(with: TimelapseComposerError.writerFailed)
            return
        }
        let canvas = request.renderContext.size
        let bounds = CGRect(origin: .zero, size: canvas)
        let transform = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: instruction.sourceSize.height)
            .concatenating(instruction.transform)
            .concatenating(CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: canvas.height))
        let video = CIImage(cvPixelBuffer: source).transformed(by: transform)
        let frame = instruction.labels.reduce(video) { image, label in label.composited(over: image) }
        context.render(frame.cropped(to: bounds), to: output, bounds: bounds, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        request.finish(withComposedVideoFrame: output)
    }
}

private extension UIImage {
    convenience init?(color: UIColor, size: CGSize) {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let rendered = UIGraphicsImageRenderer(size: size, format: format).image { context in
            color.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
        guard let cgImage = rendered.cgImage else { return nil }
        self.init(cgImage: cgImage)
    }
}
