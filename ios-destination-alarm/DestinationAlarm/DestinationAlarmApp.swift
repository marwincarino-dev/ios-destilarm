import SwiftUI

@main
struct DestinationAlarmApp: App {
    @State private var container: AppContainer
    @State private var coordinator: AppCoordinator
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let container = AppContainer()
        // Done here, not when a window appears: widget buttons can launch the app without one.
        AlarmIntentBridge.handler = container.trips
        container.trips.activate()
        container.pro.activate()
        _container = State(initialValue: container)
        _coordinator = State(initialValue: AppCoordinator(needsOnboarding: !container.preferences.hasFinishedOnboarding))
    }

    var body: some Scene {
        WindowGroup {
            RootView(container: container, coordinator: coordinator)
                .onOpenURL { url in
                    // Nothing may cover the Stop button of a ringing alarm.
                    if container.trips.trip?.isRinging != true { coordinator.open(url) }
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { container.trips.resumeTracking() }
                }
        }
    }
}
