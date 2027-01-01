import SwiftUI

struct RootView: View {
    let container: AppContainer
    @Bindable var coordinator: AppCoordinator

    var body: some View {
        NavigationStack(path: $coordinator.path) {
            HomeView(
                library: container.library,
                trips: container.trips,
                preferences: container.preferences,
                pro: container.pro,
                onSearch: { coordinator.pickPlace(for: .instant) },
                onAddSaved: { coordinator.pickPlace(for: .save($0)) },
                onEdit: coordinator.edit,
                onShowTrip: coordinator.showTrip,
                onSettings: coordinator.showSettings,
                onShowPro: coordinator.showPro
            )
            .navigationDestination(for: Route.self, destination: destination)
        }
        .sheet(item: $coordinator.sheet, onDismiss: coordinator.sheetClosed) { sheet in
            switch sheet {
            case .setAlarm(let draft):
                SetAlarmView(
                    draft: draft,
                    library: container.library,
                    trips: container.trips,
                    preferences: container.preferences,
                    pro: container.pro,
                    places: container.places,
                    tracker: container.tracker,
                    permissions: container.permissions,
                    onStarted: coordinator.alarmStarted,
                    onSaved: coordinator.alarmSaved
                )
            case .pro:
                ProSheet(access: container.pro)
            }
        }
        .fullScreenCover(isPresented: isOnboarding) {
            OnboardingView(mode: .firstRun, onFinished: finishOnboarding)
        }
        .fullScreenCover(isPresented: $coordinator.isShowingOnboardingHelp) {
            OnboardingView(mode: .help, onFinished: coordinator.finishOnboarding)
        }
        .fullScreenCover(isPresented: isRinging, onDismiss: coordinator.tripEnded) {
            RingingView(trips: container.trips)
        }
        .onChange(of: container.trips.trip) { old, new in
            // After ringing, wait for the alarm screen to close, as with sheets.
            if new == nil, old?.isRinging != true { coordinator.tripEnded() }
        }
        .onChange(of: container.trips.trip?.isRinging) { _, isRinging in
            if isRinging == true { coordinator.sheet = nil }
        }
    }

    /// A ringing alarm must stay reachable, so onboarding waits until it is stopped.
    private var isOnboarding: Binding<Bool> {
        Binding(
            get: { coordinator.isOnboarding && container.trips.trip?.isRinging != true },
            set: { _ in }
        )
    }

    private var isRinging: Binding<Bool> {
        Binding(
            // An open sheet would block the alarm screen, so wait for it to close.
            get: { container.trips.trip?.isRinging == true && coordinator.sheet == nil },
            set: { _ in }
        )
    }

    private func finishOnboarding() {
        container.preferences.hasFinishedOnboarding = true
        coordinator.finishOnboarding()
    }

    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case .search(let purpose):
            PlaceSearchView(
                places: container.places,
                onMap: { coordinator.chooseOnMap(for: purpose) },
                onPicked: { coordinator.picked($0, for: purpose) }
            )
        case .map(let purpose):
            MapPickerView(
                places: container.places,
                tracker: container.tracker,
                permissions: container.permissions
            ) { coordinator.picked($0, for: purpose) }
        case .trip:
            TripView(trips: container.trips, preferences: container.preferences)
        case .settings:
            SettingsView(
                preferences: container.preferences,
                permissions: container.permissions,
                ringer: container.ringer,
                trips: container.trips,
                pro: container.pro,
                onShowPro: coordinator.showPro,
                onShowHelp: coordinator.showOnboardingHelp,
                onShowPrivacy: coordinator.showPrivacy
            )
        case .privacy:
            PrivacyPolicyView()
        }
    }
}
