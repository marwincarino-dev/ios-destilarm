import SwiftUI

@MainActor
@Observable
final class SettingsViewModel {
    enum TestPhase: Equatable { case idle, waiting, blocked }

    private(set) var status: PermissionStatus?
    private(set) var test = TestPhase.idle

    private let permissions: any PermissionProviding
    private let ringer: any AlarmRinging
    private let trips: TripController

    init(permissions: any PermissionProviding, ringer: any AlarmRinging, trips: TripController) {
        self.permissions = permissions
        self.ringer = ringer
        self.trips = trips
    }

    /// Testing would replace the backup alarm of a trip in progress.
    var canTest: Bool { trips.trip == nil }

    func refresh() async {
        status = await permissions.status()
    }

    func startTest() async {
        guard canTest else { return }
        if let problem = await permissions.requestForTrip(), problem == .alarmsDenied {
            test = .blocked
            await refresh()
            return
        }
        await refresh()
        let sample = PlaceAlarm(
            id: UUID(),
            kind: .custom,
            customName: String(localized: "Test alarm"),
            place: Place(name: "", detail: "", coordinate: Coordinate(latitude: 0, longitude: 0)),
            trigger: AlarmTrigger(distance: 500, leadTime: nil)!,
            isSaved: false,
            createdAt: .now
        )
        do {
            try await ringer.scheduleBackup(for: sample, at: .now.addingTimeInterval(5))
            test = .waiting
        } catch {
            test = .blocked
        }
    }

    func stopTest() {
        guard test == .waiting else { return }
        if canTest { ringer.stopAll() }
        test = .idle
    }
}

struct SettingsView: View {
    @Bindable private var preferences: AppPreferences
    @State private var viewModel: SettingsViewModel
    @Environment(\.scenePhase) private var scenePhase
    private let pro: ProAccess
    private let onShowPro: () -> Void
    private let onShowHelp: () -> Void
    private let onShowPrivacy: () -> Void

    init(
        preferences: AppPreferences,
        permissions: any PermissionProviding,
        ringer: any AlarmRinging,
        trips: TripController,
        pro: ProAccess,
        onShowPro: @escaping () -> Void,
        onShowHelp: @escaping () -> Void,
        onShowPrivacy: @escaping () -> Void
    ) {
        self.preferences = preferences
        self.pro = pro
        self.onShowPro = onShowPro
        self.onShowHelp = onShowHelp
        self.onShowPrivacy = onShowPrivacy
        _viewModel = State(wrappedValue: SettingsViewModel(permissions: permissions, ringer: ringer, trips: trips))
    }

    var body: some View {
        Form {
            ProSection(access: pro, onShowPro: onShowPro)

            Section("Units") {
                Picker("Distance", selection: $preferences.units) {
                    Text("Automatic").tag(UnitPreference.automatic)
                    Text("Metric (m, km)").tag(UnitPreference.metric)
                    Text("US (ft, mi)").tag(UnitPreference.us)
                    Text("UK (yd, mi)").tag(UnitPreference.uk)
                }
            }

            TriggerSection(
                usesDistance: $preferences.usesDistance,
                distance: Binding(
                    get: { preferences.startingDistance },
                    set: { preferences.defaultDistance = $0 }
                ),
                usesLeadTime: $preferences.usesLeadTime,
                leadTime: $preferences.defaultLeadTime,
                system: preferences.system,
                title: "New alarms wake me"
            )

            Section {
                if let status = viewModel.status {
                    PermissionRow(title: "Location", state: status.location)
                    if status.location == .allowed && !status.isPrecise {
                        Label("Precise Location is off", systemImage: "exclamationmark.triangle")
                    }
                    PermissionRow(title: "Alarms", state: status.alarms)
                }
                OpenSettingsButton()
            } header: {
                Text("Permissions")
            } footer: {
                Text("Your location stays on your iPhone. TripAlarm has no account and no server.")
            }

            Section {
                Button("How TripAlarm works", action: onShowHelp)
                    .accessibilityIdentifier("how-it-works")
                Button("Privacy Policy", action: onShowPrivacy)
                    .accessibilityIdentifier("privacy-policy")
            }

            Section {
                if viewModel.test == .waiting {
                    Button("Stop Test", action: viewModel.stopTest)
                } else {
                    Button("Test Alarm") { Task { await viewModel.startTest() } }
                        .disabled(!viewModel.canTest)
                        .accessibilityIdentifier("test-alarm")
                }
            } footer: {
                VStack(alignment: .leading, spacing: 8) {
                    if viewModel.test == .blocked {
                        Text("TripAlarm is not allowed to ring. Allow it in Settings first.")
                    } else if viewModel.canTest {
                        Text("Rings after 5 seconds. Lock your phone to hear it as you would on a trip.")
                    } else {
                        Text("Available when no alarm is on.")
                    }
                    LegacyVolumeNote()
                }
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: scenePhase) { await viewModel.refresh() }
        .onDisappear(perform: viewModel.stopTest)
    }
}

private struct PermissionRow: View {
    let title: LocalizedStringKey
    let state: PermissionStatus.State

    var body: some View {
        LabeledContent(title) {
            switch state {
            case .allowed: Text("Allowed")
            case .denied: Text("Not allowed")
            case .notAsked: Text("Not asked yet")
            }
        }
    }
}
