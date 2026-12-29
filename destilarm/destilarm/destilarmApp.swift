import SwiftUI

@main
struct destilarmApp: App {
    @State private var container: AppContainer
    @State private var coordinator = AppCoordinator()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let container = AppContainer()
        // Done here, not when a window appears: widget buttons can launch the app without one.
        AlarmIntentBridge.handler = container.trips
        container.trips.activate()
        _container = State(initialValue: container)
    }

    var body: some Scene {
        WindowGroup {
            RootView(container: container, coordinator: coordinator)
                .onOpenURL { coordinator.open($0) }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { container.trips.resumeTracking() }
                }
        }
    }
}
