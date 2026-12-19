@preconcurrency import ActivityKit
import Foundation

struct RenderActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var progress: Double
        var isFinished: Bool
    }

    var title: String
}

@MainActor
enum RenderActivityCenter {

    private static var activities: [UUID: Activity<RenderActivityAttributes>] = [:]
    private static var updates: [UUID: Task<Void, Never>] = [:]

    static func start(id: UUID, title: String, progress: Double) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled, activities[id] == nil else { return }
        let state = progressState(progress)
        activities[id] = try? Activity.request(
            attributes: RenderActivityAttributes(title: title),
            content: ActivityContent(state: state, staleDate: nil)
        )
    }

    static func update(id: UUID, progress: Double) {
        guard let activity = activities[id], updates[id] == nil else { return }
        let state = progressState(progress)
        updates[id] = Task {
            await activity.update(ActivityContent(state: state, staleDate: nil))
            updates.removeValue(forKey: id)
        }
    }

    static func finish(id: UUID, success: Bool) {
        guard let activity = activities.removeValue(forKey: id) else { return }
        let pending = updates.removeValue(forKey: id)
        Task {
            // No stale "creating" write may arrive after the terminal update.
            await pending?.value
            if success {
                let state = RenderActivityAttributes.ContentState(progress: 1, isFinished: true)
                await activity.end(ActivityContent(state: state, staleDate: nil), dismissalPolicy: .immediate)
            } else {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    private static func progressState(_ progress: Double) -> RenderActivityAttributes.ContentState {
        .init(progress: progress.isFinite ? min(max(progress, 0), 0.99) : 0, isFinished: false)
    }
}
