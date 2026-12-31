import Foundation

nonisolated enum TriggerEvaluator {
    /// Poor accuracy may bring the alarm forward by at most this much, so one bad fix
    /// far from the destination cannot set it off.
    static let maximumAccuracyMargin = 250.0
    /// Every alarm rings here, even a time-only one whose estimate was wrong.
    static let arrivalRadius = 100.0
    /// Positions vaguer than this cannot be used to decide anything.
    static let worstUsableAccuracy = 1_000.0

    static func evaluate(
        trigger: AlarmTrigger,
        destination: Coordinate,
        previous: LocationSample?,
        current: LocationSample,
        timeRemaining: TimeInterval?
    ) -> RingReason? {
        guard current.accuracy >= 0, current.accuracy <= worstUsableAccuracy else { return nil }

        let distance = current.coordinate.distance(to: destination)
        let nearest = distance - min(current.accuracy, maximumAccuracyMargin)

        if let limit = trigger.distance {
            if nearest <= limit { return .distance }
            // Catches passing the destination between two fixes, for example in a tunnel.
            if let previous, destination.distance(toPathFrom: previous.coordinate, to: current.coordinate) <= limit {
                return .distance
            }
        }
        if let leadTime = trigger.leadTime {
            if let timeRemaining, timeRemaining <= leadTime { return .time }
            if nearest <= arrivalRadius { return .time }
            if let previous, destination.distance(toPathFrom: previous.coordinate, to: current.coordinate) <= arrivalRadius {
                return .time
            }
        }
        return nil
    }

    /// Whether an alarm would ring the moment it is started.
    static func isAlreadyInRange(trigger: AlarmTrigger, distance: Double) -> Bool {
        distance <= max(trigger.distance ?? 0, arrivalRadius)
    }
}

nonisolated enum TrackingPrecision: Equatable, Sendable {
    case relaxed, precise

    /// Saves battery while the trigger is far away.
    static func suitable(distance: Double, trigger: AlarmTrigger, speed: Double?) -> TrackingPrecision {
        let leadDistance = (trigger.leadTime ?? 0) * max(speed ?? 0, ArrivalEstimator.fallbackSpeed)
        return distance - max(trigger.distance ?? 0, leadDistance) > 5_000 ? .relaxed : .precise
    }
}
