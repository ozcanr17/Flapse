import AVFoundation
import Foundation
import UIKit

@MainActor
@Observable
final class TimelapseExportViewModel {

    enum Phase: Equatable {
        case idle
        case rendering
        case finished(URL)
        case failed(String)
    }

    private(set) var phase: Phase = .idle
    private(set) var progress: Double = 0
    private(set) var failedInBackground = false

    private let composer: any TimelapseComposing
    private var renderTask: Task<Void, Never>?
    private var renderID: UUID?
    private var retryAction: (() -> Void)?

    init(composer: any TimelapseComposing = TimelapseComposer()) {
        self.composer = composer
    }

    func export(
        frames: [TimelapseFrame],
        isPro: Bool,
        speed: TimelapseSpeed = .normal,
        speedMultiplier: Double? = nil,
        aspect: TimelapseAspect = .threeFour,
        zoom: Double = 1,
        soundtrackURL: URL? = nil,
        bundledBeats: [Double]? = nil,
        beatSync: Bool = false,
        manualCutTimes: [Double]? = nil,
        slowEndingFrames: Int = 0,
        soundtrackStartTime: Double = 0,
        keepsClipAudio: Bool = true,
        overlay: TimelapseOverlayOptions = TimelapseOverlayOptions(),
        smartAlignment: Bool = false,
        manualAnchor: ManualAlignment? = nil,
        manualAnchors: [ManualAlignment]? = nil,
        transition: TimelapseTransition = .cut,
        alignmentSubject: AlignmentSubject = .auto
    ) {
        renderTask?.cancel()
        renderID = nil
        guard frames.count >= 2 else {
            retryAction = nil
            phase = .failed(String(localized: "Timelapse için en az 2 çekim gerekli.", bundle: .appLanguage))
            return
        }
        let composer = composer
        let id = UUID()
        renderID = id
        phase = .rendering
        progress = 0
        failedInBackground = false
        retryAction = { [weak self] in
            self?.export(
                frames: frames, isPro: isPro, speed: speed, speedMultiplier: speedMultiplier,
                aspect: aspect, zoom: zoom, soundtrackURL: soundtrackURL, bundledBeats: bundledBeats,
                beatSync: beatSync, manualCutTimes: manualCutTimes, slowEndingFrames: slowEndingFrames,
                soundtrackStartTime: soundtrackStartTime, keepsClipAudio: keepsClipAudio,
                overlay: overlay, smartAlignment: smartAlignment,
                manualAnchor: manualAnchor, manualAnchors: manualAnchors,
                transition: transition, alignmentSubject: alignmentSubject
            )
        }
        renderTask = Task { [weak self] in
            do {
                var beats = manualCutTimes?.count == frames.count && soundtrackURL != nil ? manualCutTimes : nil
                if beats == nil, beatSync, let soundtrackURL, !frames.contains(where: { $0.videoFileURL != nil }) {
                    if let bundledBeats {
                        beats = bundledBeats
                    } else {
                        beats = try await AudioBeatAnalyzer.beats(in: soundtrackURL)
                    }
                    let duration = try await AVURLAsset(url: soundtrackURL).load(.duration).seconds
                    beats = Self.soundtrackCutTimes(
                        beats: beats ?? [], frameCount: frames.count, duration: duration,
                        startOffset: soundtrackStartTime, slowEndingFrames: slowEndingFrames
                    )
                    guard beats?.count == frames.count else { throw BeatSyncError.noReliableBeats }
                }
                let transitionPlan = transition == .adaptive
                    ? await Task.detached(priority: .userInitiated) {
                        AdaptiveEditEngine.transitionPlan(for: frames)
                    }.value
                    : nil
                var settings = TimelapseExportSettings.current(
                    isPro: isPro, speed: speed, speedMultiplier: speedMultiplier, aspect: aspect, zoom: zoom, overlay: overlay,
                    smartAlignment: smartAlignment, manualAnchor: manualAnchor, manualAnchors: manualAnchors,
                    transition: transition, transitionPlan: transitionPlan,
                    alignmentSubject: alignmentSubject,
                    soundtrackURL: soundtrackURL,
                    beatTimes: beats,
                    soundtrackStartTime: soundtrackStartTime
                )
                settings.slowEndingFrames = slowEndingFrames
                let url = try await composer.makeVideo(
                    from: frames,
                    settings: settings,
                    onProgress: { [weak self] value in
                        guard let self else { return }
                        Task { @MainActor in
                            guard self.renderID == id, self.phase == .rendering else { return }
                            self.progress = value
                        }
                    }
                )
                try Task.checkCancellation()
                self?.phase = .finished(url)
                self?.retryAction = nil
                self?.renderTask = nil
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled else { return }
                if UIApplication.shared.applicationState != .active {
                    self?.failedInBackground = true
                } else {
                    self?.retryAction = nil
                }
                self?.phase = .failed(String(localized: "Video oluşturulamadı: \(error.localizedDescription)", bundle: .appLanguage))
                self?.renderTask = nil
            }
        }
    }

    /// Render sonrası müzik senkronu ayarlandığında (yalnızca ses yeniden muxlanmış,
    /// görsel render tekrarlanmamış) sonucu doğrudan `.finished` fazına uygular.
    func applyResyncedOutput(_ url: URL) {
        guard case .finished = phase else { return }
        phase = .finished(url)
    }

    func cancel() {
        renderID = nil
        renderTask?.cancel()
        renderTask = nil
        retryAction = nil
        failedInBackground = false
        if phase == .rendering {
            phase = .idle
            progress = 0
        }
    }

    func pauseForBackgroundExpiration() {
        guard phase == .rendering else { return }
        renderID = nil
        failedInBackground = true
        renderTask?.cancel()
        renderTask = nil
        phase = .idle
    }

    private enum BeatSyncError: LocalizedError {
        case noReliableBeats

        var errorDescription: String? {
            String(localized: "Güvenilir ritim bulunamadı. Ritim senkronunu kapat veya başka bir ses dosyası seç.", bundle: .appLanguage)
        }
    }

    static func soundtrackCutTimes(
        beats: [Double], frameCount: Int, duration: Double, startOffset: Double,
        slowEndingFrames: Int
    ) -> [Double] {
        guard duration.isFinite, duration >= 1 / Double(TimelapseExportSettings.outputFPS),
              frameCount > 0 else { return [] }
        let source = beats.filter { $0.isFinite && $0 >= 0 && $0 < duration }.sorted()
        guard Set(source).count >= 2 else { return [] }
        let start = SoundtrackMuxer.normalizedStart(startOffset, duration: duration)
        let slowStart = frameCount - min(frameCount, max(0, slowEndingFrames))
        var origin = -start
        var lastTick: Double = 0
        var skippedForEnding = false
        var cuts: [Double] = []
        while cuts.count < frameCount {
            for beat in source {
                let time = origin + beat
                let tick = (time * Double(TimelapseExportSettings.outputFPS)).rounded()
                guard tick > lastTick else { continue }
                lastTick = tick
                if cuts.count >= slowStart, !skippedForEnding {
                    skippedForEnding = true
                    continue
                }
                cuts.append(time)
                skippedForEnding = false
                if cuts.count == frameCount { break }
            }
            origin += duration
        }
        return cuts
    }

    static func loopedCutTimes(beats: [Double], frameCount: Int, audioDuration: Double) -> [Double] {
        let source = beats.filter { $0.isFinite && $0 > 0 }.sorted().reduce(into: [Double]()) { result, value in
            if result.last.map({ value - $0 > 0.01 }) ?? true { result.append(value) }
        }
        guard source.count >= 2, frameCount >= 2 else { return source }
        var extended = source
        if audioDuration > 0 {
            var offset = audioDuration
            while extended.count < frameCount {
                for beat in source where extended.count < frameCount {
                    extended.append(beat + offset)
                }
                offset += audioDuration
            }
        } else {
            var gaps: [Double] = []
            for i in 1..<source.count { gaps.append(source[i] - source[i - 1]) }
            while extended.count < frameCount {
                extended.append((extended.last ?? 0) + gaps[(extended.count - 1) % gaps.count])
            }
        }
        return Array(extended.prefix(frameCount))
    }

    func waitForRender() async {
        await renderTask?.value
    }

    func retryAfterBackgroundFailure() -> Bool {
        guard failedInBackground, retryAction != nil else { return false }
        failedInBackground = false
        retryAction?()
        return true
    }
}
