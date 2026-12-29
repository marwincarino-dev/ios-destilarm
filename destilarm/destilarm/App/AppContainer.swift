import Foundation
import SwiftData
import WidgetKit

/// Composition root: the only place live services are created.
@MainActor
final class AppContainer {
    let library: AlarmLibrary
    let trips: TripController
    let preferences: AppPreferences
    let permissions: any PermissionProviding
    let ringer: any AlarmRinging
    let places: any PlaceSearching

    init() {
        #if DEBUG
        let isUITesting = ProcessInfo.processInfo.arguments.contains("-uiTesting")
        #else
        let isUITesting = false
        #endif

        let modelContainer: ModelContainer
        do {
            modelContainer = try AlarmStore.makeContainer(inMemory: isUITesting)
        } catch {
            fatalError("Could not open alarm storage: \(error)")
        }

        let preferences = AppPreferences(onUnitsChanged: { WidgetCenter.shared.reloadAllTimelines() })
        let library = AlarmLibrary(
            repository: SwiftDataAlarmRepository(container: modelContainer),
            widgets: WidgetCenterRefresher()
        )
        let permissions = Permissions()
        let ringer = Self.makeRinger()

        self.preferences = preferences
        self.library = library
        self.permissions = permissions
        self.ringer = ringer
        places = MapKitPlaceSearch()
        #if DEBUG
        if isUITesting { ringer.stopAll() }
        #endif
        trips = TripController(
            library: library,
            tracker: TripTracker(),
            ringer: ringer,
            status: TripLiveActivity(system: { preferences.system }),
            permissions: permissions,
            travelTime: MapKitTravelTime()
        )
    }

    private static func makeRinger() -> any AlarmRinging {
        if #available(iOS 26.0, *) {
            return AlarmKitRinger(fallback: LegacyRinger())
        }
        return LegacyRinger()
    }
}
