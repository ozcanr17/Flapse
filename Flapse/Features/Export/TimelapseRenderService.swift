import AVFoundation
import BackgroundTasks
import Foundation
import OSLog
import SwiftData
import UIKit

enum RenderBackgroundProgressPreference {
    static let storageKey = "render.systemBackgroundProgressEnabled"

    static func isEnabled(in defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: storageKey)
    }
}

enum TimelapseLibrary {
    @MainActor private static var pendingFileNames: Set<String> = []

    static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SavedTimelapses", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    @MainActor
    static func save(videoURL: URL, title: String, context: ModelContext) async throws -> SavedTimelapse {
        let fileName = "\(UUID().uuidString).mp4"
        pendingFileNames.insert(fileName)
        defer { pendingFileNames.remove(fileName) }
        let destination = try await Task.detached(priority: .utility) {
            let destination = directory.appendingPathComponent(fileName)
            try FileManager.default.copyItem(at: videoURL, to: destination)
            return destination
        }.value

        let asset = AVURLAsset(url: destination)
        let duration = (try? await asset.load(.duration).seconds) ?? 0
        let posterData = await makePosterData(videoURL: destination, duration: duration)

        let item = SavedTimelapse(title: title, fileName: fileName, duration: duration, posterData: posterData)
        context.insert(item)
        do {
            try context.save()
        } catch {
            context.delete(item)
            await Task.detached(priority: .utility) {
                try? FileManager.default.removeItem(at: destination)
            }.value
            throw error
        }
        return item
    }

    static func makePosterData(videoURL: URL, duration: Double? = nil) async -> Data? {
        let asset = AVURLAsset(url: videoURL)
        let resolvedDuration: Double
        if let duration {
            resolvedDuration = duration
        } else {
            resolvedDuration = (try? await asset.load(.duration).seconds) ?? 0
        }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 640, height: 640)
        generator.requestedTimeToleranceBefore = .positiveInfinity
        generator.requestedTimeToleranceAfter = .positiveInfinity
        let sampleSecond = resolvedDuration.isFinite ? min(max(resolvedDuration * 0.05, 0.05), 0.25) : 0.1
        let sampleTime = CMTime(seconds: sampleSecond, preferredTimescale: 600)
        if let cgImage = try? await generator.image(at: sampleTime).image {
            return UIImage(cgImage: cgImage).jpegData(compressionQuality: 0.8)
        }
        guard let cgImage = try? await generator.image(at: .zero).image else { return nil }
        return UIImage(cgImage: cgImage).jpegData(compressionQuality: 0.8)
    }

    static let retentionDays = 7

    @MainActor
    static func softDelete(_ item: SavedTimelapse, context: ModelContext) {
        item.deletedAt = Date.now
        try? context.save()
    }

    @MainActor
    static func restore(_ item: SavedTimelapse, context: ModelContext) {
        item.deletedAt = nil
        try? context.save()
    }

    @MainActor
    static func setHidden(_ hidden: Bool, for item: SavedTimelapse, context: ModelContext) {
        item.isHidden = hidden
        try? context.save()
    }

    @MainActor
    static func delete(_ item: SavedTimelapse, context: ModelContext) throws {
        let videoURL = item.fileURL
        context.delete(item)
        try context.save()
        if FileManager.default.fileExists(atPath: videoURL.path) {
            try FileManager.default.removeItem(at: videoURL)
        }
    }

    @MainActor
    static func purgeExpired(context: ModelContext, now: Date = Date.now) {
        guard let cutoff = Calendar.current.date(byAdding: .day, value: -retentionDays, to: now) else { return }
        let descriptor = FetchDescriptor<SavedTimelapse>(
            predicate: #Predicate { $0.deletedAt != nil }
        )
        guard let deleted = try? context.fetch(descriptor) else { return }
        for item in deleted where (item.deletedAt ?? now) < cutoff {
            // A failed database save must not be followed by any orphan deletion.
            do { try delete(item, context: context) }
            catch { return }
        }
        removeOrphanFiles(context: context)
    }

    @MainActor
    private static func removeOrphanFiles(context: ModelContext) {
        guard let all = try? context.fetch(FetchDescriptor<SavedTimelapse>()) else { return }
        let referenced = Set(all.map(\.fileName))
        let files = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        for file in files where !referenced.contains(file) && !pendingFileNames.contains(file) {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(file))
        }
    }
}

@MainActor
@Observable
final class TimelapseRenderService {

    static let shared = TimelapseRenderService()
    private let progressLog = Logger(subsystem: "rozcan.Flapse", category: "SystemRenderProgress")

    private init() {
        NotificationCenter.default.addObserver(
            forName: UIApplication.willResignActiveNotification, object: nil, queue: .main
        ) { _ in
            // The request must be submitted while the app is still foregrounded.
            // Deferring this to an async task or didEnterBackground can miss that window.
            MainActor.assumeIsolated { TimelapseRenderService.shared.prepareForBackground() }
        }
        NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { _ in
            Task { @MainActor in
                TimelapseRenderService.shared.pruneStaleJobs()
                TimelapseRenderService.shared.resumeBackgroundFailures()
            }
        }
    }

    private func resumeBackgroundFailures() {
        for job in jobs where renderRuns[job.id] == nil && job.viewModel.retryAfterBackgroundFailure() {
            rearm(job)
        }
    }

    struct Job: Identifiable {
        let id: UUID
        let title: String
        let startedAt: Date
        let viewModel: TimelapseExportViewModel
        var isSaved = false
    }

    private(set) var jobs: [Job] = []
    private var backgroundTasks: [UUID: UIBackgroundTaskIdentifier] = [:]
    private var renderRuns: [UUID: UUID] = [:]
    private var continuedTasks: [UUID: BGTask] = [:]
    private var requestedRuns: Set<UUID> = []
    private var systemProgressTasks: [UUID: Task<Void, Never>] = [:]

    var activeJobs: [Job] {
        jobs.filter { $0.viewModel.phase == .rendering }
    }

    var finishedJobs: [Job] {
        jobs.filter {
            guard !$0.isSaved else { return false }
            if case .finished(let url) = $0.viewModel.phase {
                return FileManager.default.fileExists(atPath: url.path)
            }
            return false
        }
    }

    private func pruneStaleJobs() {
        jobs.removeAll { job in
            guard case .finished(let url) = job.viewModel.phase else { return false }
            return job.isSaved || !FileManager.default.fileExists(atPath: url.path)
        }
    }

    func viewModel(for project: Project) -> TimelapseExportViewModel {
        if let job = jobs.first(where: { $0.id == project.id }) { return job.viewModel }
        let composer: any TimelapseComposing = project.category.isVideoMode ? VideoClipComposer() : TimelapseComposer()
        let job = Job(id: project.id, title: project.title, startedAt: Date.now, viewModel: TimelapseExportViewModel(composer: composer))
        jobs.append(job)
        return job.viewModel
    }

    func didStartRender(for project: Project, viewModel: TimelapseExportViewModel) {
        // Saving the previous result removes its job from the project list,
        // but the still-open studio may start another render on the same model.
        let job = Job(id: project.id, title: project.title, startedAt: .now, viewModel: viewModel)
        if let index = jobs.firstIndex(where: { $0.id == project.id }) {
            jobs[index] = job
        } else {
            jobs.append(job)
        }
        rearm(job)
    }

    private func rearm(_ job: Job) {
        guard job.viewModel.phase == .rendering, renderRuns[job.id] == nil else { return }
        let id = job.id
        let run = UUID()
        renderRuns[id] = run
        endBackgroundTask(for: id)
        let backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "timelapse-render") { [weak self] in
            Task { @MainActor in
                guard let self, self.renderRuns[id] == run, self.continuedTasks[run] == nil else { return }
                job.viewModel.pauseForBackgroundExpiration()
                self.finishRun(id: id, outcome: .interrupted)
                if UIApplication.shared.applicationState == .active {
                    self.resumeBackgroundFailures()
                }
            }
        }
        backgroundTasks[id] = backgroundTask
        Task {
            await job.viewModel.waitForRender()
            guard renderRuns[id] == run else { return }
            if case .finished = job.viewModel.phase {
                finishRun(id: id, outcome: .ready)
            } else {
                finishRun(id: id, outcome: .interrupted)
            }
        }
    }

    private func prepareForBackground() {
        guard RenderBackgroundProgressPreference.isEnabled() else { return }
        for job in activeJobs {
            let id = job.id
            guard let run = renderRuns[id], systemProgressTasks[run] == nil else { continue }
            let title = String(localized: "Timelapse", bundle: .appLanguage)
            let scheduled = submitContinuedRender(id: id, run: run, title: title)
            if scheduled {
                requestedRuns.insert(run)
            } else {
                RenderActivityCenter.start(id: run, title: title, progress: job.viewModel.progress)
            }
            systemProgressTasks[run] = Task {
                while !Task.isCancelled, renderRuns[id] == run, job.viewModel.phase == .rendering {
                    if #available(iOS 26.0, *), let task = continuedTasks[run] as? BGContinuedProcessingTask {
                        task.progress.completedUnitCount = progressUnits(job.viewModel.progress)
                    } else if !scheduled {
                        RenderActivityCenter.update(id: run, progress: job.viewModel.progress)
                    }
                    try? await Task.sleep(for: .seconds(1))
                }
            }
        }
    }

    func cancel(projectID: UUID) {
        guard let job = jobs.first(where: { $0.id == projectID }) else { return }
        job.viewModel.cancel()
        finishRun(id: projectID, outcome: .cancelled)
    }
    func discard(projectID: UUID) {
        cancel(projectID: projectID)
        jobs.removeAll { $0.id == projectID }
    }

    func saveToLibrary(projectID: UUID, title: String, url: URL, context: ModelContext) async throws {
        _ = try await TimelapseLibrary.save(videoURL: url, title: title, context: context)
        jobs.removeAll { $0.id == projectID && $0.viewModel.phase == .finished(url) }
    }

    private func endBackgroundTask(for id: UUID) {
        if let task = backgroundTasks.removeValue(forKey: id) {
            UIApplication.shared.endBackgroundTask(task)
        }
    }

    private func submitContinuedRender(id: UUID, run: UUID, title: String) -> Bool {
        guard #available(iOS 26.0, *) else { return false }
        let identifier = "rozcan.Flapse.timelapse.\(run.uuidString)"
        guard BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: .main, launchHandler: { [weak self] task in
            MainActor.assumeIsolated {
                guard let self, let task = task as? BGContinuedProcessingTask,
                      self.renderRuns[id] == run,
                      let job = self.activeJobs.first(where: { $0.id == id }) else {
                    task.setTaskCompleted(success: false)
                    return
                }
                self.continuedTasks[run] = task
                task.progress.totalUnitCount = 100
                task.progress.completedUnitCount = self.progressUnits(job.viewModel.progress)
                task.expirationHandler = { [weak self] in
                    Task { @MainActor in
                        guard let self, self.renderRuns[id] == run else { return }
                        job.viewModel.pauseForBackgroundExpiration()
                        self.finishRun(id: id, outcome: .interrupted)
                        if UIApplication.shared.applicationState == .active {
                            self.resumeBackgroundFailures()
                        }
                    }
                }
                self.endBackgroundTask(for: id)
            }
        }) else { return false }
        let request = BGContinuedProcessingTaskRequest(
            identifier: identifier,
            title: title,
            subtitle: String(localized: "Timelapse oluşturuluyor…", bundle: .appLanguage)
        )
        request.strategy = .queue
        do {
            try BGTaskScheduler.shared.submit(request)
            progressLog.debug("Continued render submitted on foreground exit")
            return true
        } catch {
            progressLog.info("Continued render submission unavailable: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    private enum Outcome: Equatable {
        case ready, cancelled, interrupted

        var subtitle: String {
            switch self {
            case .ready: String(localized: "Timelapse hazır", bundle: .appLanguage)
            case .cancelled: String(localized: "İptal", bundle: .appLanguage)
            case .interrupted: String(localized: "Video tamamlanmadı", bundle: .appLanguage)
            }
        }
    }

    private func finishRun(id: UUID, outcome: Outcome) {
        if let run = renderRuns.removeValue(forKey: id) {
            systemProgressTasks.removeValue(forKey: run)?.cancel()
            let task = continuedTasks.removeValue(forKey: run)
            if let task {
                if #available(iOS 26.0, *), let continued = task as? BGContinuedProcessingTask {
                    // The checkmark animation does not replace the caller-provided subtitle.
                    continued.updateTitle(continued.title, subtitle: outcome.subtitle)
                    if outcome == .ready { continued.progress.completedUnitCount = 100 }
                }
                task.expirationHandler = nil
                task.setTaskCompleted(success: outcome == .ready)
            }
            if requestedRuns.remove(run) != nil, task == nil, #available(iOS 26.0, *) {
                BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: "rozcan.Flapse.timelapse.\(run.uuidString)")
            }
            RenderActivityCenter.finish(id: run, success: outcome == .ready)
        }
        endBackgroundTask(for: id)
    }

    private func progressUnits(_ progress: Double) -> Int64 {
        progress.isFinite ? min(99, Int64(min(max(progress, 0), 1) * 100)) : 0
    }

}
