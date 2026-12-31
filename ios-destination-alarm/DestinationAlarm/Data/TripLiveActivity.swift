import ActivityKit
import Foundation

@MainActor
final class TripLiveActivity: TripStatusPresenting {
    private static let minimumInterval: TimeInterval = 10

    private let system: () -> DistanceSystem
    private var activity: Activity<TripActivityAttributes>?
    private var alarmID: UUID?
    private var lastState: TripActivityAttributes.ContentState?
    private var lastUpdate = Date.distantPast
    private var queue: Task<Void, Never>?

    init(system: @escaping () -> DistanceSystem) {
        self.system = system
    }

    func show(_ trip: ActiveTrip) {
        let state = TripActivityAttributes.ContentState(
            distance: trip.distance,
            timeRemaining: trip.timeRemaining,
            isSearchingForSignal: trip.isSearchingForSignal,
            isRinging: trip.isRinging
        )
        // Without movement the numbers go stale quickly, so iOS dims them.
        let content = ActivityContent(state: state, staleDate: .now.addingTimeInterval(180))

        guard let activity, alarmID == trip.alarm.id, activity.activityState == .active else {
            start(trip, content: content)
            return
        }
        let isImportant = state.isRinging != lastState?.isRinging
            || state.isSearchingForSignal != lastState?.isSearchingForSignal
        guard isImportant || Date.now.timeIntervalSince(lastUpdate) >= Self.minimumInterval else { return }
        remember(state)
        enqueue { [id = activity.id] in
            for activity in Activity<TripActivityAttributes>.activities where activity.id == id {
                await activity.update(content)
            }
        }
    }

    func end() {
        activity = nil
        alarmID = nil
        lastState = nil
        enqueue {
            for activity in Activity<TripActivityAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    private func start(_ trip: ActiveTrip, content: ActivityContent<TripActivityAttributes.ContentState>) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let attributes = TripActivityAttributes(
            kind: trip.alarm.kind,
            customName: trip.alarm.title,
            system: system()
        )
        // Fails in the background. The trip carries on, and this is retried when the app opens.
        guard let new = try? Activity.request(attributes: attributes, content: content) else { return }
        activity = new
        alarmID = trip.alarm.id
        remember(content.state)
        enqueue {
            for old in Activity<TripActivityAttributes>.activities where old.id != new.id {
                await old.end(nil, dismissalPolicy: .immediate)
            }
        }
    }

    private func remember(_ state: TripActivityAttributes.ContentState) {
        lastState = state
        lastUpdate = .now
    }

    /// Keeps updates in order, so a late one cannot follow the end.
    private func enqueue(_ work: @escaping @MainActor () async -> Void) {
        queue = Task { [previous = queue] in
            await previous?.value
            await work()
        }
    }
}
