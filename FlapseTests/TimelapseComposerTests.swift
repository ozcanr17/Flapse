import XCTest
import AVFoundation
import CryptoKit
import SwiftUI
import SwiftData
import UIKit
@testable import Flapse

final class TimelapseComposerTests: XCTestCase {
    func testMinorityAnimalDetectionsDoNotEstablishAPetLock() {
        XCTAssertEqual(TimelapseComposer.minimumSubjectEvidence(for: .animal, frameCount: 12), 7)
        XCTAssertEqual(TimelapseComposer.minimumSubjectEvidence(for: .animal, frameCount: 3), 2)
        XCTAssertEqual(TimelapseComposer.minimumSubjectEvidence(for: .baby, frameCount: 12), 4)
    }

    private func frameData(_ index: Int) -> Data {
        let size = CGSize(width: 120, height: 160)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            UIColor(hue: CGFloat(index % 10) / 10, saturation: 0.8, brightness: 0.9, alpha: 1).setFill()
            UIRectFill(CGRect(origin: .zero, size: size))
        }
        return image.jpegData(compressionQuality: 0.9)!
    }

    private func frame(_ index: Int) -> TimelapseFrame {
        TimelapseFrame(imageData: frameData(index), capturedAt: Date(timeIntervalSince1970: Double(index)))
    }

    func testFaceTrackAlignsOnlyMatchedFramesInDecodedVideo() async throws {
        let canvas = CGSize(width: 240, height: 240)
        let points = [CGPoint(x: 0.36, y: 0.37), CGPoint(x: 0.72, y: 0.65), CGPoint(x: 0.64, y: 0.58)]
        let colors: [UIColor] = [.red, .blue, .red]
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let frames = try zip(points, colors).enumerated().map { index, scene in
            let (position, color) = scene
            let image = UIGraphicsImageRenderer(size: canvas, format: format).image { context in
                UIColor.black.setFill()
                context.fill(CGRect(origin: .zero, size: canvas))
                color.setFill()
                context.cgContext.fillEllipse(in: CGRect(
                    x: position.x * canvas.width - 14, y: position.y * canvas.height - 14,
                    width: 28, height: 28
                ))
            }
            return TimelapseFrame(imageData: try XCTUnwrap(image.pngData()), capturedAt: Date(timeIntervalSince1970: Double(index)))
        }
        let composer = TimelapseComposer(detectSubject: { _, _, _ in nil }, detectFaceTrack: { _, _, _, _ in
            [FrameAnchor(center: points[0], height: 0.25, roll: 0), nil,
             FrameAnchor(center: points[2], height: 0.25, roll: 0)]
        })
        let url = try await composer.makeVideo(from: frames, settings: .init(
            renderSize: canvas, framesPerSecond: 5, includesWatermark: false,
            overlay: .init(showAppMark: false), smartAlignment: true, alignmentSubject: .baby
        ), onProgress: { _ in })
        defer { try? FileManager.default.removeItem(at: url) }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        func sample(_ image: CGImage, x: Int, y: Int) throws -> [UInt8] {
            let region = try XCTUnwrap(image.cropping(to: CGRect(x: x - 2, y: y - 2, width: 4, height: 4)))
            var bytes = [UInt8](repeating: 0, count: 4)
            try bytes.withUnsafeMutableBytes { buffer in
                let context = try XCTUnwrap(CGContext(
                    data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
                ))
                context.draw(region, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            }
            return bytes
        }
        for index in frames.indices {
            let sampled = try await generator.image(at: CMTime(value: Int64(index * 6 + 2), timescale: 30)).image
            attachFrame(sampled, named: "face-track-decoded-\(index)")
            let atTarget = try sample(sampled, x: 120, y: 101)
            if index == 1 {
                let unchanged = try sample(sampled, x: 173, y: 156)
                XCTAssertLessThan(atTarget[2], 45, "A missing identity must not center the other face.")
                XCTAssertGreaterThan(unchanged[2], 165, "A frame with no target retains its original placement: \(unchanged).")
            } else {
                XCTAssertGreaterThan(atTarget[0], 165, "Matched frame \(index) centers the same reference: \(atTarget).")
            }
        }
    }

    func test_videoDosyasiOlusur_veSuresiKareSayisinaUyar() async throws {
        let frames = (0..<8).map(frame)
        let settings = TimelapseExportSettings(
            renderSize: CGSize(width: 240, height: 320),
            framesPerSecond: 8,
            includesWatermark: true
        )

        let url = try await TimelapseComposer().makeVideo(from: frames, settings: settings, onProgress: { _ in })
        defer { try? FileManager.default.removeItem(at: url) }

        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        let duration = try await AVURLAsset(url: url).load(.duration)
        XCTAssertEqual(duration.seconds, 3.0, accuracy: 0.15)
    }

    func testOutroAndLocalCaptionUseTheSelectedLanguage() throws {
        for (language, expected) in [("en", "days of change"), ("de", "Tage"), ("ar", "من التغيير")] {
            let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
            let bundle = try XCTUnwrap(Bundle(path: path))
            let locale = Locale(identifier: language)
            let copy = TimelapseComposer.OutroCopy(days: 5, bundle: bundle, locale: locale)
            XCTAssertTrue(copy.subtitle.contains(expected), "\(language): \(copy.subtitle)")
            XCTAssertNotEqual(copy.credit, "Flapse ile hazırlandı", language)
            XCTAssertEqual(CaptionWriter.draft(title: "Demo", days: 5, bundle: bundle, locale: locale), "Demo — \(copy.subtitle)")
        }
    }

    func testDateAndNotePlatesStayInsideEveryCorner() throws {
        for canvas in [CGSize(width: 240, height: 320), CGSize(width: 480, height: 240)] {
            for corner in OverlayCorner.allCases {
                let plate = try XCTUnwrap(TimelapseComposer.overlayLabel(String(repeating: "Uzun örnek ", count: 20), canvas: canvas, corner: corner))
                XCTAssertTrue(CGRect(origin: .zero, size: canvas).contains(plate.background))
                XCTAssertTrue(plate.background.contains(plate.frame))
                XCTAssertLessThanOrEqual(plate.background.width, canvas.width * 0.45 + 0.001)
            }
        }
    }

    func testVideoClipExportDrawsNotePlateAndAppendsTwoSecondOutro() async throws {
        let canvas = CGSize(width: 240, height: 320)
        let source = try await TimelapseComposer().makeVideo(
            from: [frame(0), frame(0)],
            settings: TimelapseExportSettings(renderSize: canvas, framesPerSecond: 4, includesWatermark: false, overlay: .init(showAppMark: false)),
            onProgress: { _ in }
        )
        defer { try? FileManager.default.removeItem(at: source) }
        let note = "Read this"
        let corner = OverlayCorner.topRight
        let clips = [TimelapseFrame(imageData: frameData(0), capturedAt: .now, videoFileURL: source)]
        let bareResult: URL
        do {
            bareResult = try await VideoClipComposer().makeVideo(
                from: clips,
                settings: TimelapseExportSettings(renderSize: canvas, framesPerSecond: 4, includesWatermark: false, overlay: .init(showAppMark: false)),
                onProgress: { _ in }
            )
        } catch {
            XCTFail("Video clip export without labels: \(error)")
            return
        }
        defer { try? FileManager.default.removeItem(at: bareResult) }
        let sourceDuration = try await AVURLAsset(url: source).load(.duration)
        let bareDuration = try await AVURLAsset(url: bareResult).load(.duration)
        XCTAssertEqual(bareDuration.seconds - sourceDuration.seconds, 2, accuracy: 0.08)

        let result: URL
        do {
            result = try await VideoClipComposer().makeVideo(
                from: clips,
                settings: TimelapseExportSettings(renderSize: canvas, framesPerSecond: 4, includesWatermark: false,
                                                  overlay: .init(note: note, notePosition: corner, showAppMark: false)),
                onProgress: { _ in }
            )
        } catch {
            XCTFail("Video clip export with a note: \(error)")
            return
        }
        defer { try? FileManager.default.removeItem(at: result) }
        let asset = AVURLAsset(url: result)
        let resultDuration = try await asset.load(.duration)
        XCTAssertEqual(resultDuration.seconds - sourceDuration.seconds, 2, accuracy: 0.08)

        let label = try XCTUnwrap(TimelapseComposer.overlayLabel(note, canvas: canvas, corner: corner))
        let generator = AVAssetImageGenerator(asset: asset)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let duringClip = try await generator.image(at: CMTime(value: 2, timescale: 30)).image
        let inside = try XCTUnwrap(pixel(in: duringClip, x: Int(label.background.midX), y: Int(label.background.minY) + 1))
        let outside = try XCTUnwrap(pixel(in: duringClip, x: Int(label.background.midX), y: Int(label.background.minY) - 2))
        XCTAssertLessThan(inside.r, outside.r * 0.8)
        let outro = try await generator.image(at: resultDuration - CMTime(value: 6, timescale: 30)).image
        let outroInside = try XCTUnwrap(pixel(in: outro, x: Int(label.background.midX), y: Int(label.background.minY) + 1))
        let outroOutside = try XCTUnwrap(pixel(in: outro, x: Int(label.background.midX), y: Int(label.background.minY) - 2))
        XCTAssertEqual(outroInside.r, outroOutside.r, accuracy: 0.05)
        attachFrame(duringClip, named: "video-clip-note-plate")
    }

    func testPhotoExportDrawsDateAndNoteBackgrounds() async throws {
        let canvas = CGSize(width: 240, height: 320)
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        let input = TimelapseFrame(imageData: frameData(0), capturedAt: date)
        let note = "Read this"
        let url = try await TimelapseComposer().makeVideo(
            from: [input, input],
            settings: TimelapseExportSettings(renderSize: canvas, framesPerSecond: 4, includesWatermark: false,
                                              overlay: .init(showDate: true, note: note, showAppMark: false)),
            onProgress: { _ in }
        )
        defer { try? FileManager.default.removeItem(at: url) }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let image = try await generator.image(at: CMTime(value: 2, timescale: 30)).image
        let dateText = TimelapseComposer.makeDateFormatter(locale: AppLanguage.currentLocale).string(from: date)
        for (text, corner) in [(dateText, OverlayCorner.topLeft), (note, OverlayCorner.topRight)] {
            let label = try XCTUnwrap(TimelapseComposer.overlayLabel(text, canvas: canvas, corner: corner))
            let x = Int(label.background.midX)
            let inside = try XCTUnwrap(pixel(in: image, x: x, y: Int(label.background.minY) + 1))
            let outside = try XCTUnwrap(pixel(in: image, x: x, y: Int(label.background.minY) - 2))
            XCTAssertLessThan(inside.r, outside.r * 0.8)
        }
        attachFrame(image, named: "photo-timelapse-date-and-note-plates")
    }

    func testVideoLabelsKeepRotatedClipFraming() async throws {
        let inputSize = CGSize(width: 240, height: 320)
        let canvas = CGSize(width: 320, height: 240)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let pattern = UIGraphicsImageRenderer(size: inputSize, format: format).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(origin: .zero, size: inputSize))
            UIColor.green.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 120, height: 160))
            UIColor.blue.setFill()
            context.fill(CGRect(x: 120, y: 160, width: 120, height: 160))
        }
        let frame = TimelapseFrame(imageData: try XCTUnwrap(pattern.pngData()), capturedAt: .now)
        let source = try await TimelapseComposer().makeVideo(
            from: [frame, frame],
            settings: .init(renderSize: inputSize, framesPerSecond: 4, includesWatermark: false, overlay: .init(showAppMark: false)),
            onProgress: { _ in }
        )
        defer { try? FileManager.default.removeItem(at: source) }

        let asset = AVURLAsset(url: source)
        let sourceTracks = try await asset.loadTracks(withMediaType: .video)
        let track = try XCTUnwrap(sourceTracks.first)
        let composition = AVMutableComposition()
        let rotatedTrack = try XCTUnwrap(composition.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid))
        let duration = try await asset.load(.duration)
        try rotatedTrack.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: track, at: .zero)
        rotatedTrack.preferredTransform = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: inputSize.height, ty: 0)
        let rotated = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathExtension("mp4")
        let writer = try XCTUnwrap(AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetPassthrough))
        defer { try? FileManager.default.removeItem(at: rotated) }
        try await writer.export(to: rotated, as: .mp4)
        let clips = [TimelapseFrame(imageData: frame.imageData, capturedAt: frame.capturedAt, videoFileURL: rotated)]
        var images: [CGImage] = []
        for showLabel in [false, true] {
            let url = try await VideoClipComposer().makeVideo(
                from: clips,
                settings: .init(renderSize: canvas, framesPerSecond: 4, includesWatermark: false,
                                overlay: .init(note: showLabel ? "Read this" : "", showAppMark: false)),
                onProgress: { _ in }
            )
            defer { try? FileManager.default.removeItem(at: url) }
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.requestedTimeToleranceBefore = .zero
            generator.requestedTimeToleranceAfter = .zero
            images.append(try await generator.image(at: CMTime(value: 3, timescale: 30)).image)
        }
        for (x, y) in [(50, 50), (270, 50), (50, 190), (270, 190)] {
            let plain = try XCTUnwrap(pixel(in: images[0], x: x, y: y))
            let labeled = try XCTUnwrap(pixel(in: images[1], x: x, y: y))
            XCTAssertEqual(plain.r, labeled.r, accuracy: 0.08)
            XCTAssertEqual(plain.g, labeled.g, accuracy: 0.08)
            XCTAssertEqual(plain.b, labeled.b, accuracy: 0.08)
        }
        attachFrame(images[1], named: "rotated-video-clip-with-note")
    }

    private func attachFrame(_ frame: CGImage, named name: String) {
        let attachment = XCTAttachment(image: UIImage(cgImage: frame))
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func test_kaydedilenVideo_icinThumbnailUretilir() async throws {
        let url = try await TimelapseComposer().makeVideo(
            from: (0..<3).map(frame),
            settings: TimelapseExportSettings(
                renderSize: CGSize(width: 240, height: 320),
                framesPerSecond: 4,
                includesWatermark: false
            ),
            onProgress: { _ in }
        )
        defer { try? FileManager.default.removeItem(at: url) }

        let posterData = await TimelapseLibrary.makePosterData(videoURL: url)

        XCTAssertNotNil(posterData)
        XCTAssertNotNil(posterData.flatMap(UIImage.init(data:)))
    }

    func testMuxWritesAudibleFadesIntoExportedSamples() async throws {
        let video = try await TimelapseComposer().makeVideo(
            from: (0..<8).map(frame),
            settings: TimelapseExportSettings(renderSize: CGSize(width: 240, height: 320), framesPerSecond: 8, includesWatermark: false),
            onProgress: { _ in }
        )
        let tone = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).caf")
        defer {
            try? FileManager.default.removeItem(at: video)
            try? FileManager.default.removeItem(at: tone)
        }
        let rate = 44_100.0
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1))
        let samples = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(rate * 5)))
        samples.frameLength = samples.frameCapacity
        let channel = try XCTUnwrap(samples.floatChannelData)[0]
        for index in 0..<Int(samples.frameLength) {
            channel[index] = Float(sin(2 * .pi * 440 * Double(index) / rate)) * 0.25
        }
        do {
            let file = try AVAudioFile(forWriting: tone, settings: format.settings)
            try file.write(from: samples)
        }

        let originalVideo = try await videoDigest(at: video)
        let output = try await SoundtrackMuxer.mux(videoURL: video, audioURL: tone)
        defer { try? FileManager.default.removeItem(at: output) }
        let asset = AVURLAsset(url: output)
        let duration = try await asset.load(.duration).seconds
        let exportedVideoTracks = try await asset.loadTracks(withMediaType: .video)
        let exportedVideo = try XCTUnwrap(exportedVideoTracks.first)
        let size = try await exportedVideo.load(.naturalSize)
        XCTAssertEqual(size, CGSize(width: 240, height: 320))
        XCTAssertEqual(duration, 3, accuracy: 0.15)
        let muxedVideo = try await videoDigest(at: output)
        XCTAssertEqual(muxedVideo, originalVideo, "The soundtrack must not re-encode the video stream.")
        let audio = try AVAudioFile(forReading: output)
        let middle = try rms(audio, at: duration / 2)
        XCTAssertGreaterThan(middle, 0.1)
        XCTAssertLessThan(try rms(audio, at: 0.05), middle * 0.35)
        XCTAssertLessThan(try rms(audio, at: duration - 0.15), middle * 0.35)
    }

    private func videoDigest(at url: URL) async throws -> SHA256.Digest {
        let asset = AVURLAsset(url: url)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        let track = try XCTUnwrap(tracks.first)
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: nil)
        XCTAssertTrue(reader.canAdd(output))
        reader.add(output)
        XCTAssertTrue(reader.startReading())
        var digest = SHA256()
        var count = 0
        while let sample = output.copyNextSampleBuffer() {
            guard let block = CMSampleBufferGetDataBuffer(sample) else { continue }
            let length = CMBlockBufferGetDataLength(block)
            var bytes = Data(count: length)
            let result = bytes.withUnsafeMutableBytes { buffer in
                buffer.baseAddress.map { CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: length, destination: $0) }
            }
            XCTAssertEqual(result, 0)
            digest.update(data: bytes)
            count += 1
        }
        XCTAssertGreaterThan(count, 0)
        XCTAssertEqual(reader.status, .completed)
        return digest.finalize()
    }

    private func rms(_ file: AVAudioFile, at seconds: Double) throws -> Float {
        let rate = file.processingFormat.sampleRate
        file.framePosition = AVAudioFramePosition(seconds * rate)
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(rate * 0.1)))
        try file.read(into: buffer)
        let count = Int(buffer.frameLength)
        XCTAssertGreaterThan(count, 0)
        let values = try XCTUnwrap(buffer.floatChannelData)[0]
        return sqrt((0..<count).reduce(Float(0)) { $0 + values[$1] * values[$1] } / Float(max(1, count)))
    }

    @MainActor
    func testStudioCanSaveDisplayedResultWithoutAnActiveRenderJob() async throws {
        let container = try ModelContainer(for: SavedTimelapse.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        let source = try await TimelapseComposer().makeVideo(
            from: [frame(0), frame(1)],
            settings: TimelapseExportSettings(renderSize: CGSize(width: 120, height: 160), framesPerSecond: 4, includesWatermark: false),
            onProgress: { _ in }
        )
        defer { try? FileManager.default.removeItem(at: source) }
        try await TimelapseRenderService.shared.saveToLibrary(projectID: UUID(), title: "Studio", url: source, context: context)
        let saved = try XCTUnwrap(context.fetch(FetchDescriptor<SavedTimelapse>()).first)
        defer { try? TimelapseLibrary.delete(saved, context: context) }
        XCTAssertEqual(saved.title, "Studio")
        XCTAssertEqual(try Data(contentsOf: saved.fileURL), try Data(contentsOf: source))
    }

    func test_yumusakGecis_yuksekCozunurlukte_videoUretir() async throws {
        let frames = (0..<8).map(frame)
        let settings = TimelapseExportSettings(
            renderSize: CGSize(width: 2160, height: 2880),
            framesPerSecond: 8,
            includesWatermark: false,
            transition: .smooth
        )

        let url = try await TimelapseComposer().makeVideo(from: frames, settings: settings, onProgress: { _ in })
        defer { try? FileManager.default.removeItem(at: url) }

        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        let duration = try await AVURLAsset(url: url).load(.duration)
        XCTAssertEqual(duration.seconds, 3.0, accuracy: 0.4)
    }

    func test_ikidenAzKare_hataVerir() async {
        do {
            _ = try await TimelapseComposer().makeVideo(
                from: [frame(0)],
                settings: .current(isPro: false),
                onProgress: { _ in }
            )
            XCTFail("notEnoughFrames hatası bekleniyordu")
        } catch {
            XCTAssertEqual(error as? TimelapseComposerError, .notEnoughFrames)
        }
    }

    func test_bozukKareVerisi_hataVerir() async {
        do {
            _ = try await TimelapseComposer().makeVideo(
                from: [
                    TimelapseFrame(imageData: Data([0x00]), capturedAt: Date(timeIntervalSince1970: 0)),
                    TimelapseFrame(imageData: Data([0x01]), capturedAt: Date(timeIntervalSince1970: 1))
                ],
                settings: .current(isPro: false),
                onProgress: { _ in }
            )
            XCTFail("frameDecodingFailed hatası bekleniyordu")
        } catch {
            XCTAssertEqual(error as? TimelapseComposerError, .frameDecodingFailed)
        }
    }
    func test_zoomKucultunce_siyahBantYerineBulanikZeminCizilir() async throws {
        let frames = (0..<3).map(frame)
        let settings = TimelapseExportSettings.current(isPro: false, zoom: 0.5)

        let url = try await TimelapseComposer().makeVideo(from: frames, settings: settings, onProgress: { _ in })
        defer { try? FileManager.default.removeItem(at: url) }

        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let cgImage = try await generator.image(at: CMTime(value: 1, timescale: 30)).image

        let corner = try XCTUnwrap(pixel(in: cgImage, x: 4, y: 4))
        let brightness = max(corner.r, corner.g, corner.b)
        XCTAssertGreaterThan(brightness, 0.1, "Köşe simsiyah — bulanık zemin çizilmemiş")
    }

    func test_outroZemini_sonKareninBulanigi_siyahDegil() async throws {
        let frames = (0..<3).map(frame)
        let settings = TimelapseExportSettings.current(isPro: false)

        let url = try await TimelapseComposer().makeVideo(from: frames, settings: settings, onProgress: { _ in })
        defer { try? FileManager.default.removeItem(at: url) }

        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let time = CMTime(seconds: duration.seconds - 0.2, preferredTimescale: 600)
        let cgImage = try await generator.image(at: time).image

        let corner = try XCTUnwrap(pixel(in: cgImage, x: 4, y: 4))
        let theme = AppTheme(rawValue: UserDefaults.standard.string(forKey: AppTheme.storageKey) ?? "") ?? .filmNegative
        let canvas = UIColor(theme.palette.canvas).resolvedColor(with: .current)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        canvas.getRed(&r, green: &g, blue: &b, alpha: &a)
        XCTAssertEqual(corner.r, r, accuracy: 0.12, "Outro zemini tema renginde değil")
        XCTAssertEqual(corner.g, g, accuracy: 0.12)
        XCTAssertEqual(corner.b, b, accuracy: 0.12)
    }

    func test_flowMorph_araKareUretir() throws {
        func square(at x: CGFloat) -> CGImage {
            let format = UIGraphicsImageRendererFormat(); format.scale = 1
            return UIGraphicsImageRenderer(size: CGSize(width: 240, height: 320), format: format).image { _ in
                UIColor.black.setFill(); UIRectFill(CGRect(x: 0, y: 0, width: 240, height: 320))
                UIColor.white.setFill(); UIRectFill(CGRect(x: x, y: 130, width: 60, height: 60))
            }.cgImage!
        }
        let frames = FlowMorpher.morphFrames(
            from: square(at: 40), to: square(at: 140),
            steps: 3, canvas: CGSize(width: 240, height: 320)
        )
        let produced = try XCTUnwrap(frames)
        XCTAssertEqual(produced.count, 3)

        let mid = produced[1]
        let midPixel = try XCTUnwrap(pixel(in: mid, x: 120, y: 160))
        XCTAssertGreaterThan(midPixel.r, 0.15, "Orta karede kare ara konumda değil — morph çalışmıyor")
    }

    func testCoupleLandscapeFrameFitsInsidePortraitCanvas() {
        let rect = TimelapseFrameLayout.aspectFitRect(
            for: CGSize(width: 1600, height: 900),
            canvas: CGSize(width: 900, height: 1600)
        )

        XCTAssertEqual(rect.width, 900, accuracy: 0.001)
        XCTAssertEqual(rect.height, 506.25, accuracy: 0.001)
        XCTAssertEqual(rect.midX, 450, accuracy: 0.001)
        XCTAssertEqual(rect.midY, 800, accuracy: 0.001)
    }

    func testCouplePortraitFrameFitsInsideLandscapeCanvas() {
        let rect = TimelapseFrameLayout.aspectFitRect(
            for: CGSize(width: 900, height: 1600),
            canvas: CGSize(width: 1600, height: 900)
        )

        XCTAssertEqual(rect.width, 506.25, accuracy: 0.001)
        XCTAssertEqual(rect.height, 900, accuracy: 0.001)
        XCTAssertEqual(rect.midX, 800, accuracy: 0.001)
        XCTAssertEqual(rect.midY, 450, accuracy: 0.001)
        XCTAssertEqual(TimelapseFrameLayout.losslessZoom(0.75), 0.75)
        XCTAssertEqual(TimelapseFrameLayout.losslessZoom(2), 1)
    }

    private func pixel(in image: CGImage, x: Int, y: Int) -> (r: CGFloat, g: CGFloat, b: CGFloat)? {
        guard let data = image.dataProvider?.data as Data? else { return nil }
        let bytesPerRow = image.bytesPerRow
        let bpp = image.bitsPerPixel / 8
        let offset = y * bytesPerRow + x * bpp
        guard offset + 2 < data.count else { return nil }
        return (CGFloat(data[offset]) / 255, CGFloat(data[offset + 1]) / 255, CGFloat(data[offset + 2]) / 255)
    }
}

final class TimelapseExportSettingsTests: XCTestCase {

    func test_proAyarlari_yuksekCozunurlukVeFiligransiz() {
        let settings = TimelapseExportSettings.current(isPro: true)

        XCTAssertEqual(settings.renderSize, CGSize(width: 2160, height: 2880))
        XCTAssertFalse(settings.includesWatermark)
    }

    func test_ucretsizAyarlar_dusukCozunurlukVeFiligranli() {
        let settings = TimelapseExportSettings.current(isPro: false)

        XCTAssertEqual(settings.renderSize, CGSize(width: 720, height: 960))
        XCTAssertTrue(settings.includesWatermark)
    }

    func test_varsayilanHiz_normaldirVe4fpsdir() {
        XCTAssertEqual(TimelapseExportSettings.current(isPro: false).framesPerSecond, 4)
        XCTAssertEqual(TimelapseExportSettings.current(isPro: true).framesPerSecond, 4)
    }

    func test_hizSeciminiKareHizinaUygular() {
        XCTAssertEqual(TimelapseExportSettings.current(isPro: false, speed: .quarter).framesPerSecond, 1)
        XCTAssertEqual(TimelapseExportSettings.current(isPro: false, speed: .slow).framesPerSecond, 2)
        XCTAssertEqual(TimelapseExportSettings.current(isPro: true, speed: .fast).framesPerSecond, 8)
        XCTAssertEqual(TimelapseExportSettings.current(isPro: true, speed: .turbo).framesPerSecond, 12)
    }

    func test_besHizSecenegiVar() {
        XCTAssertEqual(TimelapseSpeed.allCases.count, 5)
        XCTAssertEqual(TimelapseSpeed.allCases.map(\.displayName),
                       ["0.25×", "0.5×", "1×", "2×", "3×"])
    }

    func test_akilliHizalama_varsayilanKapali_ayarlaAcilir() {
        XCTAssertFalse(TimelapseExportSettings.current(isPro: true).smartAlignment)
        XCTAssertTrue(TimelapseExportSettings.current(isPro: true, smartAlignment: true).smartAlignment)
    }

    func test_hizDegisikligi_cozunurlukVeFiligraniEtkilemez() {
        let free = TimelapseExportSettings.current(isPro: false, speed: .turbo)
        XCTAssertEqual(free.renderSize, CGSize(width: 720, height: 960))
        XCTAssertTrue(free.includesWatermark)
    }
}
