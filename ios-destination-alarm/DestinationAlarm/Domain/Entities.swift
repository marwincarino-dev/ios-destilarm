import Foundation

nonisolated struct Coordinate: Hashable, Sendable {
    let latitude: Double
    let longitude: Double

    /// Great-circle distance in metres.
    func distance(to other: Coordinate) -> Double {
        let radius = 6_371_000.0
        let lat1 = latitude * .pi / 180
        let lat2 = other.latitude * .pi / 180
        let dLat = lat2 - lat1
        let dLon = (other.longitude - longitude) * .pi / 180
        let a = sin(dLat / 2) * sin(dLat / 2) + cos(lat1) * cos(lat2) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * radius * asin(min(1, sqrt(a)))
    }

    /// The closest this point comes to the straight path between two others, in metres.
    /// Uses a flat projection, which is accurate enough over the length of a commute.
    func distance(toPathFrom start: Coordinate, to end: Coordinate) -> Double {
        let metersPerDegree = 111_195.0
        let scale = cos(latitude * .pi / 180)
        func project(_ c: Coordinate) -> (x: Double, y: Double) {
            ((c.longitude - longitude) * metersPerDegree * scale, (c.latitude - latitude) * metersPerDegree)
        }
        let a = project(start), b = project(end)
        let dx = b.x - a.x, dy = b.y - a.y
        let lengthSquared = dx * dx + dy * dy
        guard lengthSquared > 0 else { return hypot(a.x, a.y) }
        let t = min(1, max(0, -(a.x * dx + a.y * dy) / lengthSquared))
        return hypot(a.x + t * dx, a.y + t * dy)
    }
}

nonisolated struct LocationSample: Equatable, Sendable {
    let coordinate: Coordinate
    /// Radius of uncertainty in metres. Negative means the position is invalid.
    let accuracy: Double
    let timestamp: Date
}

/// When to ring. At least one part is always set; with both, whichever comes first rings.
nonisolated struct AlarmTrigger: Hashable, Sendable {
    let distance: Double?
    let leadTime: TimeInterval?

    init?(distance: Double?, leadTime: TimeInterval?) {
        guard distance != nil || leadTime != nil else { return nil }
        self.distance = distance
        self.leadTime = leadTime
    }
}

nonisolated struct Place: Hashable, Sendable {
    let name: String
    let detail: String
    let coordinate: Coordinate

    /// The same place with its pin corrected, such as to another exit of a station.
    /// Returns `nil` when the new position is too far away to keep the name.
    func corrected(to newCoordinate: Coordinate) -> Place? {
        guard coordinate.distance(to: newCoordinate) <= 300 else { return nil }
        return Place(name: name, detail: detail, coordinate: newCoordinate)
    }
}

nonisolated struct PlaceAlarm: Identifiable, Hashable, Sendable {
    let id: UUID
    var kind: PlaceKind
    var customName: String
    var place: Place
    var trigger: AlarmTrigger
    /// Saved alarms stay in the list after a trip. Instant alarms are deleted.
    var isSaved: Bool
    var isOn = false
    var backupDate: Date?
    var createdAt: Date

    var title: String { kind.title(customName: customName.isEmpty ? place.name : customName) }
}

nonisolated enum RingReason: Equatable, Sendable {
    case distance, time, backup
}

nonisolated struct ActiveTrip: Equatable, Sendable {
    enum Phase: Equatable, Sendable {
        case tracking
        case ringing(RingReason)
    }

    var alarm: PlaceAlarm
    var phase: Phase = .tracking
    var distance: Double?
    var timeRemaining: TimeInterval?
    var isSearchingForSignal = false

    var isRinging: Bool { phase != .tracking }
}

nonisolated enum StartProblem: Error, Equatable, Sendable {
    case locationDenied
    case preciseLocationOff
    case alarmsDenied
    case locationUnavailable
    case alreadyInRange(distance: Double)
    case alarmFailed
}
