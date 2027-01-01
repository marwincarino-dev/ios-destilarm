import Foundation
import SwiftData
import WidgetKit

/// Composition root: the only place live services are created.
@MainActor
final class AppContainer {
    let library: AlarmLibrary
    let trips: TripController
    let preferences: AppPreferences
    let pro: ProAccess
    let permissions: any PermissionProviding
    let ringer: any AlarmRinging
    let places: any PlaceSearching
    let tracker: any LocationTracking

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

        #if DEBUG
        if isUITesting {
            // Keep interface tests on the factory defaults, even after an earlier run changed them.
            let defaults = AppGroup.defaults
            defaults.removeObject(forKey: AppPreferences.Key.usesDistance)
            defaults.removeObject(forKey: AppPreferences.Key.usesLeadTime)
            defaults.removeObject(forKey: AppPreferences.Key.distance)
            defaults.removeObject(forKey: AppPreferences.Key.leadTime)
            // Existing interface tests start on Home. `-showOnboarding` keeps the stored first-run flag.
            let arguments = ProcessInfo.processInfo.arguments
            if arguments.contains("-resetOnboarding") {
                defaults.removeObject(forKey: AppPreferences.Key.onboarding)
            } else if !arguments.contains("-showOnboarding") {
                defaults.set(true, forKey: AppPreferences.Key.onboarding)
            }
        }
        #endif
        let preferences = AppPreferences(onUnitsChanged: { WidgetCenter.shared.reloadAllTimelines() })
        let library = AlarmLibrary(
            repository: SwiftDataAlarmRepository(container: modelContainer),
            widgets: WidgetCenterRefresher()
        )
        let permissions = Permissions()
        let ringer = Self.makeRinger()

        self.preferences = preferences
        pro = ProAccess(store: Self.makeProStore(), onChange: { WidgetCenter.shared.reloadAllTimelines() })
        self.library = library
        self.permissions = permissions
        self.ringer = ringer
        places = MapKitPlaceSearch()
        tracker = TripTracker()
        #if DEBUG
        if isUITesting { ringer.stopAll() }
        #endif
        trips = TripController(
            library: library,
            tracker: tracker,
            ringer: ringer,
            status: TripLiveActivity(system: { preferences.system }),
            permissions: permissions,
            travelTime: MapKitTravelTime()
        )
    }

    /// Interface tests pass `-proUnlocked` or `-proLocked` to skip the App Store.
    private static func makeProStore() -> any ProPurchasing {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-proUnlocked") { return DebugProStore(owned: true) }
        if arguments.contains("-proLocked") || arguments.contains("-uiTesting") { return DebugProStore(owned: false) }
        #endif
        return StoreKitProStore()
    }

    private static func makeRinger() -> any AlarmRinging {
        if #available(iOS 26.0, *) {
            return AlarmKitRinger(fallback: LegacyRinger())
        }
        return LegacyRinger()
    }
}
