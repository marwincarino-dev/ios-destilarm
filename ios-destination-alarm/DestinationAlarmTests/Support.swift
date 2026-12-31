import Foundation
@testable import DestinationAlarm

/// A straight line north towards a destination, so distances are easy to reason about.
enum Track {
    static let destination = Coordinate(latitude: 14.5547, longitude: 121.0244)
    static let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    static func point(metersAway: Double) -> Coordinate {
        Coordinate(latitude: destination.latitude - metersAway / 111_194.93, longitude: destination.longitude)
    }

    static func sample(_ metersAway: Double, at seconds: TimeInterval, accuracy: Double = 10) -> LocationSample {
        LocationSample(
            coordinate: point(metersAway: metersAway),
            accuracy: accuracy,
            timestamp: start.addingTimeInterval(seconds)
        )
    }
}

func makeAlarm(
    kind: PlaceKind = .custom,
    distance: Double? = 500,
    leadTime: TimeInterval? = nil,
    isSaved: Bool = false
) -> PlaceAlarm {
    PlaceAlarm(
        id: UUID(),
        kind: kind,
        customName: "",
        place: Place(name: "Ayala Station", detail: "Makati", coordinate: Track.destination),
        trigger: AlarmTrigger(distance: distance, leadTime: leadTime)!,
        isSaved: isSaved,
        createdAt: Track.start
    )
}

@MainActor
final class MemoryRepository: AlarmRepository {
    var alarms: [UUID: PlaceAlarm] = [:]
    func all() throws -> [PlaceAlarm] { Array(alarms.values) }
    func save(_ alarm: PlaceAlarm) throws { alarms[alarm.id] = alarm }
    func delete(id: UUID) throws { alarms[id] = nil }
}

@MainActor
final class StubTracker: LocationTracking {
    let samples = AsyncStream<LocationSample> { _ in }
    var current: LocationSample?
    var isRunning = false
    var precision: TrackingPrecision?
    func currentLocation() async -> LocationSample? { current }
    func start() { isRunning = true }
    func stop() { isRunning = false }
    func setPrecision(_ precision: TrackingPrecision) { self.precision = precision }
}

@MainActor
final class StubRinger: AlarmRinging {
    struct Failure: Error {}
    let events = AsyncStream<RingerEvent> { _ in }
    var backup: Date?
    var backupHistory: [Date] = []
    var rung: [UUID] = []
    var stopCount = 0
    var shouldFail = false
    func scheduleBackup(for alarm: PlaceAlarm, at date: Date) async throws {
        if shouldFail { throw Failure() }
        await Task.yield()
        backup = date
        backupHistory.append(date)
    }
    func ring(_ alarm: PlaceAlarm) async { rung.append(alarm.id); backup = nil }
    func stopAll() { stopCount += 1; backup = nil }
}

@MainActor
final class StubStatus: TripStatusPresenting {
    var last: ActiveTrip?
    func show(_ trip: ActiveTrip) { last = trip }
    func end() { last = nil }
}

@MainActor
final class StubPermissions: PermissionProviding {
    var problem: StartProblem?
    func requestForTrip() async -> StartProblem? { problem }
    func requestLocation() async -> Bool { true }
    func status() async -> PermissionStatus { .init(location: .allowed, isPrecise: true, alarms: .allowed) }
}

/// Answers a search only when the test calls `answer`.
@MainActor
final class StubPlaces: PlaceSearching {
    private var waiter: CheckedContinuation<[PlaceSuggestion], Never>?
    var isWaiting: Bool { waiter != nil }

    func answer(_ suggestions: [PlaceSuggestion]) {
        waiter?.resume(returning: suggestions)
        waiter = nil
    }
    func suggestions(for query: String) async -> [PlaceSuggestion] {
        await withCheckedContinuation { waiter = $0 }
    }
    func place(for suggestion: PlaceSuggestion) async -> Place? { nil }
    func place(at coordinate: Coordinate) async -> Place {
        Place(name: "Looked up", detail: "", coordinate: coordinate)
    }
    func currentCoordinate() -> Coordinate? { nil }
}

struct NoTravelTime: TravelTimeProviding {
    func travelTime(from start: Coordinate, to end: Coordinate) async -> TimeInterval? { nil }
}

struct NoWidgets: WidgetRefreshing { func refresh() {} }

/// A trip controller with everything around it faked, and a clock the test moves.
@MainActor
final class TripHarness {
    let repository = MemoryRepository()
    let tracker = StubTracker()
    let ringer = StubRinger()
    let status = StubStatus()
    let permissions = StubPermissions()
    let library: AlarmLibrary
    private(set) var trips: TripController!
    var time = Track.start

    init(existing: [PlaceAlarm] = []) {
        for alarm in existing { repository.alarms[alarm.id] = alarm }
        library = AlarmLibrary(repository: repository, widgets: NoWidgets())
        trips = TripController(
            library: library,
            tracker: tracker,
            ringer: ringer,
            status: status,
            permissions: permissions,
            travelTime: NoTravelTime(),
            now: { [unowned self] in time }
        )
    }

    func start(_ alarm: PlaceAlarm, metersAway: Double) async throws {
        tracker.current = LocationSample(
            coordinate: Track.point(metersAway: metersAway), accuracy: 10, timestamp: time
        )
        try await trips.start(alarm)
    }

    func move(to metersAway: Double, after seconds: TimeInterval, accuracy: Double = 10) async {
        time += seconds
        await trips.process(LocationSample(
            coordinate: Track.point(metersAway: metersAway), accuracy: accuracy, timestamp: time
        ))
        await trips.settleBackup()
    }

    func wait(_ seconds: TimeInterval) async {
        time += seconds
        await trips.tick()
    }
}
