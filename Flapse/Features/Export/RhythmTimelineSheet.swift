import AVFoundation
import SwiftUI

/// Photo and audio tracks share one video-time axis. Moving the audio leaves
/// the photo boundaries fixed so the same edit can be passed to the renderer.
struct RhythmTimelineSheet: View {
    let frames: [TimelapseFrame]
    let soundtrack: URL
    let bundledBeats: [Double]?
    let initialOffset: Double
    let existingCuts: [Double]?
    let followsBeats: Bool
    let speed: Double
    let slowEndingFrames: Int
    let onApply: (Double, [Double]) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.theme) private var theme
    @State private var player = AVPlayer()
    @State private var cuts: [Double] = []
    @State private var analysis: AudioBeatAnalyzer.TimelineAnalysis?
    @State private var audioDuration = 0.0
    @State private var offset = 0.0
    @State private var playhead = 0.0
    @State private var isPlaying = false
    @State private var isPreparingPlayback = false
    @State private var playbackTask: Task<Void, Never>?
    @State private var dragOffset: Double?
    @State private var error: String?

    private var duration: Double { cuts.last ?? 0 }
    private var starts: [Double] { [0] + cuts.dropLast() }
    private var frameIndex: Int { cuts.firstIndex { $0 > playhead } ?? max(0, cuts.count - 1) }
    private var span: Double { min(8, max(duration, 0.1)) }
    private var pageStart: Double { min(floor(playhead / span) * span, max(0, duration - span)) }
    private var maxOffset: Double { max(0, audioDuration - 0.1) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let error {
                        Text(error).foregroundStyle(theme.inkMuted)
                    } else if cuts.isEmpty {
                        ProgressView()
                    } else {
                        RhythmThumbnail(data: frames[frameIndex].imageData, maxPixelSize: 720)
                            .frame(height: 220)
                            .frame(maxWidth: .infinity)
                            .clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                            .id(frameIndex)
                        timeline
                        if analysis?.beats.isEmpty == true {
                            Text("Güvenilir vuruş bulunamadı. Sesi elle hizalayabilirsin.")
                                .font(Theme.caption(12))
                                .foregroundStyle(theme.inkMuted)
                        }
                        playbackControls
                        if frameIndex < cuts.count - 1 {
                            HStack {
                                Text("Bu karenin geçişi")
                                    .font(Theme.caption(13))
                                Spacer()
                                Button { shiftCut(by: -1) } label: {
                                    Image(systemName: "minus").frame(width: 44, height: 44)
                                        .liquidGlassStyle(cornerRadius: 22, interactive: true)
                                }
                                .accessibilityLabel(Text("Geçişi bir video karesi öne al"))
                                Button { shiftCut(by: 1) } label: {
                                    Image(systemName: "plus").frame(width: 44, height: 44)
                                        .liquidGlassStyle(cornerRadius: 22, interactive: true)
                                }
                                .accessibilityLabel(Text("Geçişi bir video karesi sonraya al"))
                            }
                            .buttonStyle(.plain)
                        }
                        VStack(alignment: .leading, spacing: 5) {
                            Text("Müziğin başlangıcı")
                            Slider(value: Binding(get: { offset }, set: { pause(); offset = $0 }),
                                   in: 0...max(0.001, maxOffset))
                                .disabled(maxOffset == 0 || isPreparingPlayback)
                                .accessibilityLabel(Text("Müziğin başlangıcı"))
                                .accessibilityIdentifier("rhythmSoundtrackOffset")
                            Text(offset.formatted(.number.precision(.fractionLength(2))) + " s")
                                .monospacedDigit()
                        }
                        .font(Theme.caption(13))
                        .tint(theme.accent)
                    }
                }
                .padding(18)
            }
            .background(theme.canvas)
            .navigationTitle("Ritim Zaman Çizelgesi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("İptal") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Uygula") {
                        onApply(offset, cuts)
                        dismiss()
                    }
                    .disabled(cuts.isEmpty)
                }
            }
        }
        .task { await prepare() }
        .task(id: isPlaying) {
            guard isPlaying else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(40))
                guard !Task.isCancelled else { return }
                let seconds = player.currentTime().seconds
                if seconds.isFinite { playhead = min(duration, seconds) }
                if playhead >= duration - 0.015 {
                    playhead = duration
                    pause()
                    return
                }
            }
        }
        .onDisappear { pause() }
    }

    private var timeline: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Kareler").font(Theme.caption(13))
            GeometryReader { proxy in
                let width = proxy.size.width
                let positions = starts
                ZStack(alignment: .leading) {
                    ForEach(positions.indices.filter { cuts[$0] > pageStart && positions[$0] < pageStart + span }, id: \.self) { index in
                        let left = max(positions[index], pageStart)
                        let right = min(cuts[index], pageStart + span)
                        RhythmThumbnail(data: frames[index].imageData, maxPixelSize: 140)
                            .frame(width: max(1, (right - left) / span * width - 1), height: 44)
                            .clipped()
                            .offset(x: (left - pageStart) / span * width)
                    }
                    playheadLine(width: width)
                }
                .frame(width: width, height: 44, alignment: .leading)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onEnded { value in
                    pause()
                    playhead = min(duration, max(0, pageStart + value.location.x / max(width, 1) * span))
                })
            }
            .frame(height: 44)
            Text("Sesi kaydırarak karelerle hizala").font(Theme.caption(13))
            GeometryReader { proxy in
                Canvas { context, size in
                    guard let analysis, audioDuration > 0, !analysis.peaks.isEmpty else { return }
                    var wave = Path()
                    for x in 0..<max(1, Int(size.width)) {
                        let source = (pageStart + Double(x) / max(size.width, 1) * span + offset)
                            .truncatingRemainder(dividingBy: audioDuration)
                        let index = min(analysis.peaks.count - 1, Int(source / audioDuration * Double(analysis.peaks.count)))
                        let amplitude = max(1, CGFloat(analysis.peaks[index]).squareRoot() * size.height * 0.44)
                        wave.move(to: CGPoint(x: CGFloat(x), y: size.height / 2 - amplitude))
                        wave.addLine(to: CGPoint(x: CGFloat(x), y: size.height / 2 + amplitude))
                    }
                    context.stroke(wave, with: .color(theme.accent.opacity(0.65)))
                    let start = pageStart + offset
                    let end = start + span
                    let firstLoop = Int(start / audioDuration)
                    let lastLoop = Int(end / audioDuration)
                    var markers = Path()
                    for loop in firstLoop...lastLoop {
                        for beat in analysis.beats {
                            let time = Double(loop) * audioDuration + beat
                            guard time >= start && time < end else { continue }
                            let x = (time - start) / span * size.width
                            markers.move(to: CGPoint(x: x, y: 0))
                            markers.addLine(to: CGPoint(x: x, y: size.height))
                        }
                    }
                    context.stroke(markers, with: .color(theme.ink.opacity(0.55)))
                }
                .overlay(alignment: .leading) { playheadLine(width: proxy.size.width) }
                .contentShape(Rectangle())
                .gesture(DragGesture().onChanged { value in
                    if dragOffset == nil { pause(); dragOffset = offset }
                    let delta = value.translation.width / max(proxy.size.width, 1) * span
                    offset = min(maxOffset, max(0, (dragOffset ?? offset) - delta))
                }.onEnded { _ in dragOffset = nil })
                .accessibilityHidden(true)
            }
            .frame(height: 54)
        }
        .foregroundStyle(theme.ink)
        .padding(12)
        .adaptiveGlassSurface(in: RoundedRectangle(cornerRadius: 16), fallback: theme.surface)
    }

    private func playheadLine(width: CGFloat) -> some View {
        Rectangle().fill(theme.ink).frame(width: 2)
            .offset(x: min(max(0, (playhead - pageStart) / span * width), max(0, width - 2)))
            .allowsHitTesting(false)
    }

    private var playbackControls: some View {
        HStack(spacing: 12) {
            Button {
                if isPlaying || isPreparingPlayback { pause() } else { play() }
            } label: {
                Image(systemName: isPlaying || isPreparingPlayback ? "pause.fill" : "play.fill")
                    .frame(width: 44, height: 44)
                    .liquidGlassStyle(cornerRadius: 22, interactive: true)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isPlaying || isPreparingPlayback ? Text("Duraklat") : Text("Oynat"))
            Slider(value: Binding(get: { playhead }, set: { pause(); playhead = $0 }),
                   in: 0...max(0.1, duration))
                .accessibilityLabel(Text("Video konumu"))
                .tint(theme.accent)
            Text(playhead.formatted(.number.precision(.fractionLength(1))) + " s")
                .font(Theme.caption(12)).monospacedDigit()
        }
    }

    private func prepare() async {
        do {
            let seconds = try await AVURLAsset(url: soundtrack).load(.duration).seconds
            guard seconds.isFinite, seconds >= 0.1, !frames.isEmpty else {
                throw TimelapseComposerError.writerFailed
            }
            let result = try await AudioBeatAnalyzer.timeline(in: soundtrack, knownBeats: bundledBeats)
            try Task.checkCancellation()
            guard !result.peaks.isEmpty else { throw TimelapseComposerError.writerFailed }
            analysis = result
            audioDuration = seconds
            offset = SoundtrackMuxer.normalizedStart(initialOffset, duration: seconds)
            let planned = followsBeats ? TimelapseExportViewModel.soundtrackCutTimes(
                beats: result.beats, frameCount: frames.count, duration: seconds,
                startOffset: offset, slowEndingFrames: slowEndingFrames
            ) : []
            let outputFPS = Double(TimelapseExportSettings.outputFPS)
            let fps = min(12, max(1, (speed * 4).rounded()))
            let hold = (outputFPS / fps).rounded()
            var tick = 0.0
            let regular = frames.indices.map { index in
                tick += hold * (index >= frames.count - slowEndingFrames ? 2 : 1)
                return tick / outputFPS
            }
            let selected = existingCuts ?? (planned.count == frames.count ? planned : regular)
            cuts = selected.map { ($0 * outputFPS).rounded() / outputFPS }
        } catch is CancellationError {
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func pause() {
        playbackTask?.cancel()
        playbackTask = nil
        isPreparingPlayback = false
        isPlaying = false
        player.pause()
    }

    private func shiftCut(by ticks: Int) {
        let index = frameIndex
        guard index + 1 < cuts.count else { return }
        pause()
        let fps = Double(TimelapseExportSettings.outputFPS)
        let previous = index == 0 ? 0 : (cuts[index - 1] * fps).rounded()
        let next = (cuts[index + 1] * fps).rounded()
        let current = (cuts[index] * fps).rounded()
        let adjusted = min(next - 1, max(previous + 1, current + Double(ticks))) / fps
        cuts[index] = adjusted
        playhead = min(playhead, adjusted - 0.5 / fps)
    }

    private func play() {
        if playhead >= duration - 0.015 { playhead = 0 }
        isPreparingPlayback = true
        let start = offset
        playbackTask = Task {
            defer { if !Task.isCancelled { isPreparingPlayback = false } }
            do {
                let asset = AVURLAsset(url: soundtrack)
                let audioLength = try await asset.load(.duration)
                let composition = AVMutableComposition()
                guard let source = try await asset.loadTracks(withMediaType: .audio).first,
                      let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
                else { throw TimelapseComposerError.writerFailed }
                try Task.checkCancellation()
                try SoundtrackMuxer.fillAudio(
                    track, from: source, audioDuration: audioLength,
                    until: CMTime(seconds: duration, preferredTimescale: 600), startOffset: start
                )
                player.replaceCurrentItem(with: AVPlayerItem(asset: composition))
                await player.seek(to: CMTime(seconds: playhead, preferredTimescale: 600),
                                  toleranceBefore: .zero, toleranceAfter: .zero)
                try Task.checkCancellation()
                isPlaying = true
                player.play()
            } catch is CancellationError {
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

private struct RhythmThumbnail: View {
    let data: Data
    let maxPixelSize: CGFloat
    @State private var image: UIImage?

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black.opacity(0.12)
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                }
            }
            .clipped()
        }
        .task { image = await ImageDownsampler.image(from: data, maxPixelSize: maxPixelSize) }
    }
}
