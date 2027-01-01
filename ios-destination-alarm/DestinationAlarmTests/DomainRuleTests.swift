import Foundation
import Testing
@testable import DestinationAlarm

@Suite("Trigger rules")
struct TriggerEvaluatorTests {
    private func evaluate(
        distance: Double?, leadTime: TimeInterval? = nil,
        previous: LocationSample? = nil, current: LocationSample, remaining: TimeInterval? = nil
    ) throws -> RingReason? {
        TriggerEvaluator.evaluate(
            trigger: try #require(AlarmTrigger(distance: distance, leadTime: leadTime)),
            destination: Track.destination,
            previous: previous,
            current: current,
            timeRemaining: remaining
        )
    }

    @Test("Rings only inside the distance", arguments: [(2_000.0, false), (520.0, false), (505.0, true), (480.0, true), (0.0, true)])
    func distance(metersAway: Double, rings: Bool) throws {
        let reason = try evaluate(distance: 500, current: Track.sample(metersAway, at: 0))
        #expect((reason == .distance) == rings)
    }

    @Test("Poor accuracy rings sooner, but only by a limited amount")
    func accuracyMargin() throws {
        #expect(try evaluate(distance: 500, current: Track.sample(690, at: 0, accuracy: 200)) == .distance)
        #expect(try evaluate(distance: 500, current: Track.sample(1_200, at: 0, accuracy: 900)) == nil)
        #expect(try evaluate(distance: 500, current: Track.sample(100, at: 0, accuracy: -1)) == nil)
        #expect(try evaluate(distance: 500, current: Track.sample(100, at: 0, accuracy: 3_000)) == nil)
    }

    @Test("Rings when a tunnel hides the moment the destination was passed")
    func passedBetweenFixes() throws {
        let before = Track.sample(3_000, at: 0), after = Track.sample(-2_000, at: 300)
        #expect(try evaluate(distance: 500, previous: before, current: after) == .distance)
        #expect(try evaluate(distance: nil, leadTime: 300, previous: before, current: after) == .time)
    }

    @Test("Time rings on the estimate, or on arrival if there is none")
    func time() throws {
        let far = Track.sample(4_000, at: 0)
        #expect(try evaluate(distance: nil, leadTime: 300, current: far, remaining: 301) == nil)
        #expect(try evaluate(distance: nil, leadTime: 300, current: far, remaining: 300) == .time)
        #expect(try evaluate(distance: nil, leadTime: 300, current: far) == nil)
        #expect(try evaluate(distance: nil, leadTime: 300, current: Track.sample(80, at: 0)) == .time)
    }

    @Test("With both, whichever comes first rings")
    func both() throws {
        let far = Track.sample(4_000, at: 0), near = Track.sample(450, at: 0)
        #expect(try evaluate(distance: 500, leadTime: 300, current: far, remaining: 200) == .time)
        #expect(try evaluate(distance: 500, leadTime: 300, current: near, remaining: 900) == .distance)
        #expect(try evaluate(distance: 500, leadTime: 300, current: far, remaining: 900) == nil)
    }

    @Test("A trigger needs at least one part")
    func emptyTrigger() {
        #expect(AlarmTrigger(distance: nil, leadTime: nil) == nil)
    }

    @Test("Accuracy is relaxed only while the trigger is far away")
    func precision() throws {
        let trigger = try #require(AlarmTrigger(distance: 500, leadTime: nil))
        #expect(TrackingPrecision.suitable(distance: 20_000, trigger: trigger, speed: nil) == .relaxed)
        #expect(TrackingPrecision.suitable(distance: 4_000, trigger: trigger, speed: nil) == .precise)
        let early = try #require(AlarmTrigger(distance: nil, leadTime: 600))
        #expect(TrackingPrecision.suitable(distance: 20_000, trigger: early, speed: 30) == .precise)
    }
}

@Suite("Arrival estimates")
struct ArrivalEstimatorTests {
    private func ride(from start: Double, speed: Double, seconds: Int, step: Int = 5) -> ArrivalEstimator {
        var estimator = ArrivalEstimator(destination: Track.destination)
        for t in stride(from: 0, through: seconds, by: step) {
            estimator.add(Track.sample(start - speed * Double(t), at: Double(t)))
        }
        return estimator
    }

    @Test("Steady movement gives an accurate estimate")
    func steady() throws {
        let estimator = ride(from: 10_000, speed: 20, seconds: 120)
        let remaining = try #require(estimator.measuredTimeRemaining(at: Track.start + 120))
        #expect(abs(remaining - 7_600 / 20) < 10)
    }

    @Test("A fast first reading does not dominate the estimate")
    func noisyStart() throws {
        var estimator = ArrivalEstimator(destination: Track.destination)
        for (time, travelled) in [(0.0, 0.0), (5, 150), (10, 250), (15, 350), (20, 450), (25, 550)] {
            estimator.add(Track.sample(10_000 - travelled, at: time))
        }
        let speed = try #require(estimator.measuredSpeed)
        #expect(abs(speed - 22) < 0.5)
    }

    @Test("No estimate before there is enough movement")
    func tooEarly() {
        #expect(ride(from: 10_000, speed: 20, seconds: 10).measuredTimeRemaining(at: Track.start + 10) == nil)
        #expect(ride(from: 10_000, speed: 0, seconds: 300).measuredTimeRemaining(at: Track.start + 300) == nil)
    }

    @Test("Waiting at a station does not push arrival far away")
    func stationStop() throws {
        var estimator = ride(from: 10_000, speed: 20, seconds: 120)
        for t in stride(from: 125, through: 300, by: 5) {
            estimator.add(Track.sample(7_600, at: Double(t)))
        }
        let remaining = try #require(estimator.measuredTimeRemaining(at: Track.start + 300))
        #expect(remaining < 400)
    }

    @Test("A hint is shown before movement, then ignored")
    func hint() throws {
        var estimator = ArrivalEstimator(destination: Track.destination)
        estimator.add(Track.sample(10_000, at: 0))
        estimator.setHint(travelTime: 1_200, at: Track.start)
        #expect(estimator.timeRemaining(at: Track.start + 60) == 1_140)
        #expect(estimator.measuredTimeRemaining(at: Track.start + 60) == nil)
        for t in stride(from: 5, through: 60, by: 5) {
            estimator.add(Track.sample(10_000 - 25 * Double(t), at: Double(t)))
        }
        #expect(try #require(estimator.timeRemaining(at: Track.start + 60)) < 400)
    }

    @Test("The backup is never later than the predicted arrival", arguments: [
        (500.0 as Double?, nil as TimeInterval?), (nil, 300), (500, 300), (5_000, nil),
    ])
    func backup(distance: Double?, leadTime: TimeInterval?) throws {
        let estimator = ride(from: 20_000, speed: 20, seconds: 120)
        let now = Track.start + 120
        let trigger = try #require(AlarmTrigger(distance: distance, leadTime: leadTime))
        let arrival = now + (try #require(estimator.measuredTimeRemaining(at: now)))
        let backup = estimator.backupDate(for: trigger, at: now)
        #expect(backup < arrival)
        #expect(backup >= now + ArrivalEstimator.minimumBackupDelay)
    }
}

@Suite("Units")
struct UnitTests {
    @Test("Automatic follows the region", arguments: [
        ("en_US", DistanceSystem.us), ("en_GB", .uk), ("en_PH", .metric), ("de_DE", .metric), ("ja_JP", .metric),
    ])
    func region(identifier: String, expected: DistanceSystem) {
        #expect(DistanceSystem.resolve(.automatic, locale: Locale(identifier: identifier)) == expected)
        #expect(DistanceSystem.resolve(.uk, locale: Locale(identifier: identifier)) == .uk)
    }

    @Test("Distances read naturally", arguments: [
        (500.0, DistanceSystem.metric, "en_PH", "500 m"),
        (996, .metric, "en_PH", "1 km"),
        (1_240, .metric, "en_PH", "1.2 km"),
        (1_240, .metric, "de_DE", "1,2 km"),
        (482.8, .us, "en_US", "0.3 mi"),
        (90, .us, "en_US", "300 ft"),
        (45.72, .uk, "en_GB", "50 yd"),
        (45.72, .us, "en_US", "150 ft"),
        (457.2, .uk, "en_GB", "500 yd"),
        (1_609.344, .uk, "en_GB", "1 mi"),
    ])
    func distance(meters: Double, system: DistanceSystem, locale: String, expected: String) {
        #expect(TripText.distance(meters, system: system, locale: Locale(identifier: locale)) == expected)
    }

    @Test("Every default is close to 500 metres", arguments: [DistanceSystem.metric, .us, .uk])
    func defaults(system: DistanceSystem) {
        #expect(abs(system.defaultPreset - 500) < 50)
        #expect(system.presets == system.presets.sorted())
    }

    @Test("Durations are never zero")
    func duration() {
        let us = Locale(identifier: "en_US")
        #expect(TripText.duration(10, locale: us) == "1 min")
        #expect(TripText.duration(300, locale: us) == "5 min")
        #expect(TripText.duration(4_200, locale: us) == "1 hr, 10 min")
    }

    @MainActor
    @Test("A stored default keeps its distance when units change")
    func preferenceAcrossUnits() throws {
        let name = "test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = AppPreferences(defaults: defaults)
        preferences.units = .metric
        preferences.defaultDistance = 1_000
        preferences.units = .us
        #expect(preferences.startingDistance == 1_000)
        #expect(AppPreferences(defaults: defaults).units == .us)
    }

    @MainActor
    @Test("New alarms wake by time, and distance stays off until it is chosen")
    func defaultTriggers() throws {
        let name = "test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = AppPreferences(defaults: defaults)
        #expect(preferences.usesLeadTime)
        #expect(!preferences.usesDistance)
        #expect(preferences.defaultLeadTime == 5 * 60)
    }

    @MainActor
    @Test("Onboarding is unfinished until it is completed, then stays finished")
    func onboardingFlag() throws {
        let name = "test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let preferences = AppPreferences(defaults: defaults)
        #expect(!preferences.hasFinishedOnboarding)
        preferences.hasFinishedOnboarding = true
        #expect(AppPreferences(defaults: defaults).hasFinishedOnboarding)
    }

    @Test("Metric distances include the short stops and the longer commute")
    func metricDistanceChoices() {
        #expect(DistanceSystem.metric.presets == [50, 100, 200, 300, 500, 1_000, 2_000, 3_000])
    }

    @Test("Distance choices cover a short hop through a longer commute", arguments: [DistanceSystem.metric, .us, .uk])
    func distanceChoices(system: DistanceSystem) {
        #expect(system.presets.contains(system.defaultPreset))
        #expect(system.presets.first! < 100)
        #expect(system.presets.first! < system.defaultPreset)
        #expect(system.presets.last! >= 3_000)
    }

    @Test("Time choices start at 5 minutes and then step by 10 minutes to 1 hour")
    func timeChoices() {
        #expect(TriggerLimits.menuLeadTime == [5, 10, 20, 30, 40, 50, 60].map { Double($0) * 60 })
    }
}
