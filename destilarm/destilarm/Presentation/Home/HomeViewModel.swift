import Foundation
import Observation

@MainActor
@Observable
final class HomeViewModel {
    private let library: AlarmLibrary
    private let trips: TripController
    private let preferences: AppPreferences
    private let pro: ProAccess

    init(library: AlarmLibrary, trips: TripController, preferences: AppPreferences, pro: ProAccess) {
        self.library = library
        self.trips = trips
        self.preferences = preferences
        self.pro = pro
    }

    var alarms: [PlaceAlarm] { library.saved }
    var trip: ActiveTrip? { trips.trip }
    var system: DistanceSystem { preferences.system }

    /// Home and Office are offered until they exist.
    var missingKinds: [PlaceKind] {
        [.home, .office].filter { kind in !library.saved.contains { $0.kind == kind } }
    }

    func canAdd(_ kind: PlaceKind) -> Bool { pro.canSave(kind) }

    var problem: StartProblem? {
        get { trips.reportedProblem }
        set { trips.reportedProblem = newValue }
    }

    func isOn(_ alarm: PlaceAlarm) -> Bool {
        trips.startingAlarmID == alarm.id || trips.trip?.alarm.id == alarm.id
    }

    func setOn(_ isOn: Bool, alarm: PlaceAlarm) {
        Task {
            if isOn {
                await trips.startSavedAlarm(id: alarm.id)
            } else if trips.trip?.alarm.id == alarm.id {
                await trips.end()
            }
        }
    }

    func delete(_ alarm: PlaceAlarm) {
        Task {
            if trips.trip?.alarm.id == alarm.id { await trips.end() }
            try? library.delete(id: alarm.id)
        }
    }
}
