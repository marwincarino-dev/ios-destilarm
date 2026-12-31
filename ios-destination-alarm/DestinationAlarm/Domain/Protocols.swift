import Foundation

@MainActor
protocol AlarmRepository {
    func all() throws -> [PlaceAlarm]
    func save(_ alarm: PlaceAlarm) throws
    func delete(id: UUID) throws
}

@MainActor
protocol LocationTracking: AnyObject {
    /// Fixes for the current trip, newest only if the reader falls behind.
    var samples: AsyncStream<LocationSample> { get }
    /// A one-off position, or `nil` if none arrives in a reasonable time.
    func currentLocation() async -> LocationSample?
    func start()
    func stop()
    func setPrecision(_ precision: TrackingPrecision)
}

nonisolated enum RingerEvent: Equatable, Sendable {
    /// The backup alarm started ringing by itself.
    case backupFired
    /// The user silenced the alarm outside the app's own screens.
    case silenced
}

@MainActor
protocol AlarmRinging: AnyObject {
    var events: AsyncStream<RingerEvent> { get }
    /// Replaces any earlier backup. The earlier one stays in place if this throws.
    func scheduleBackup(for alarm: PlaceAlarm, at date: Date) async throws
    /// Rings now and removes the backup.
    func ring(_ alarm: PlaceAlarm) async
    /// Silences and removes everything.
    func stopAll()
}

@MainActor
protocol TripStatusPresenting: AnyObject {
    func show(_ trip: ActiveTrip)
    func end()
}

@MainActor
protocol TravelTimeProviding {
    func travelTime(from start: Coordinate, to end: Coordinate) async -> TimeInterval?
}

nonisolated struct PermissionStatus: Equatable, Sendable {
    enum State: Equatable, Sendable { case notAsked, allowed, denied }
    var location: State
    var isPrecise: Bool
    var alarms: State
}

@MainActor
protocol PermissionProviding {
    /// Asks for whatever is missing and returns what still blocks an alarm, if anything.
    func requestForTrip() async -> StartProblem?
    /// Asks for location while the app is in use, and returns whether it is allowed.
    func requestLocation() async -> Bool
    func status() async -> PermissionStatus
}

nonisolated struct PlaceSuggestion: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let subtitle: String
}

@MainActor
protocol PlaceSearching: AnyObject {
    func suggestions(for query: String) async -> [PlaceSuggestion]
    func place(for suggestion: PlaceSuggestion) async -> Place?
    func place(at coordinate: Coordinate) async -> Place
    func currentCoordinate() -> Coordinate?
}

@MainActor
protocol WidgetRefreshing {
    func refresh()
}
