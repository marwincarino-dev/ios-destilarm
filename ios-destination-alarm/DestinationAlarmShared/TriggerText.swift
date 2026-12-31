import Foundation

nonisolated enum TriggerText {
    /// For example "500 m before", "5 min before" or "500 m or 5 min before".
    static func summary(distance: Double?, leadTime: TimeInterval?, system: DistanceSystem) -> LocalizedStringResource {
        switch (distance, leadTime) {
        case let (distance?, leadTime?):
            "\(TripText.distance(distance, system: system)) or \(TripText.duration(leadTime)) before"
        case let (distance?, nil):
            "\(TripText.distance(distance, system: system)) before"
        case let (nil, leadTime?):
            "\(TripText.duration(leadTime)) before"
        case (nil, nil):
            ""
        }
    }
}
