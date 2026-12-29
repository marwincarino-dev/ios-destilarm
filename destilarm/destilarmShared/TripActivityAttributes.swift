import ActivityKit
import Foundation

nonisolated struct TripActivityAttributes: ActivityAttributes {
    nonisolated struct ContentState: Codable, Hashable {
        var distance: Double?
        var timeRemaining: TimeInterval?
        var isSearchingForSignal: Bool
        var isRinging: Bool
    }

    var kind: PlaceKind
    var customName: String
    var system: DistanceSystem

    var title: String { kind.title(customName: customName) }
}
