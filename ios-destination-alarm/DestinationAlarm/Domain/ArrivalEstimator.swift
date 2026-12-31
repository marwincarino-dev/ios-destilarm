import Foundation

/// Predicts arrival from how quickly the straight-line distance to the destination shrinks.
///
/// Stops at stations are ignored rather than averaged in, so waiting one stop away does not
/// push the alarm later. That and the straight-line distance both make it ring early, not late.
nonisolated struct ArrivalEstimator: Sendable {
    /// Assumed speed when none has been measured: slow enough for buses, about 29 km/h.
    static let fallbackSpeed = 8.0
    static let minimumBackupDelay: TimeInterval = 45

    let destination: Coordinate

    private(set) var lastDistance: Double?
    private var lastDate: Date?
    private var anchor: (distance: Double, date: Date)?
    private var closingSpeed: Double?
    private var movingTime: TimeInterval = 0
    private var hintedArrival: Date?

    init(destination: Coordinate) {
        self.destination = destination
    }

    mutating func add(_ sample: LocationSample) {
        let distance = sample.coordinate.distance(to: destination)
        lastDistance = distance
        lastDate = sample.timestamp

        guard sample.accuracy <= 200 else { return }
        guard let previous = anchor else {
            anchor = (distance, sample.timestamp)
            return
        }
        let elapsed = sample.timestamp.timeIntervalSince(previous.date)
        guard elapsed >= 5 else { return }
        anchor = (distance, sample.timestamp)

        let speed = min((previous.distance - distance) / elapsed, 100)
        guard speed > 1 else { return }
        movingTime += elapsed
        // A plain average at first, so one noisy reading cannot dominate, then a moving one.
        let weight = max(elapsed / movingTime, 1 - exp(-min(elapsed, 60) / 45))
        closingSpeed = closingSpeed.map { $0 + weight * (speed - $0) } ?? speed
    }

    /// An outside travel-time estimate. Used for display and the backup alarm, never to ring.
    mutating func setHint(travelTime: TimeInterval, at date: Date) {
        hintedArrival = date.addingTimeInterval(travelTime)
    }

    /// Speed towards the destination, once there is enough movement to trust it.
    var measuredSpeed: Double? {
        movingTime >= 20 ? closingSpeed : nil
    }

    /// Seconds to arrival based on measured movement only.
    func measuredTimeRemaining(at date: Date) -> TimeInterval? {
        guard let lastDistance, let lastDate, let measuredSpeed else { return nil }
        let sinceSample = max(0, date.timeIntervalSince(lastDate))
        return max(0, lastDistance / measuredSpeed - sinceSample)
    }

    /// Seconds to arrival for display, falling back to the hint before there is movement.
    func timeRemaining(at date: Date) -> TimeInterval? {
        if let measured = measuredTimeRemaining(at: date) { return measured }
        guard let hintedArrival, hintedArrival > date else { return nil }
        return hintedArrival.timeIntervalSince(date)
    }

    /// When the backup alarm should ring if no further location arrives: the predicted moment
    /// the trigger is met, which is never later than the predicted arrival.
    func backupDate(for trigger: AlarmTrigger, at date: Date) -> Date {
        guard let lastDistance else {
            return date.addingTimeInterval(Self.minimumBackupDelay)
        }
        let speed = max(measuredSpeed ?? 0, Self.fallbackSpeed)
        var arrival = lastDistance / speed
        if measuredSpeed == nil, let hintedArrival, hintedArrival > date {
            arrival = min(arrival, hintedArrival.timeIntervalSince(date))
        }

        var delay = arrival
        if let distance = trigger.distance {
            delay = min(delay, arrival * max(0, lastDistance - distance) / max(lastDistance, 1))
        }
        if let leadTime = trigger.leadTime {
            delay = min(delay, arrival - leadTime)
        }
        return date.addingTimeInterval(max(delay, Self.minimumBackupDelay))
    }
}
