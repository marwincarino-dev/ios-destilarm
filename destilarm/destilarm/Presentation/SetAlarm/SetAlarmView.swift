import MapKit
import SwiftUI

struct SetAlarmView: View {
    @State private var viewModel: SetAlarmViewModel
    @Environment(\.dismiss) private var dismiss
    private let pro: ProAccess

    init(
        draft: AlarmDraft,
        library: AlarmLibrary,
        trips: TripController,
        preferences: AppPreferences,
        pro: ProAccess,
        onStarted: @escaping () -> Void,
        onSaved: @escaping () -> Void
    ) {
        self.pro = pro
        _viewModel = State(wrappedValue: SetAlarmViewModel(
            draft: draft,
            library: library,
            trips: trips,
            preferences: preferences,
            pro: pro,
            onStarted: onStarted,
            onSaved: onSaved
        ))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    PlaceMap(place: viewModel.place, radius: viewModel.usesDistance ? viewModel.distance : nil)
                        .listRowInsets(EdgeInsets())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(viewModel.place.name).font(.headline)
                        if !viewModel.place.detail.isEmpty {
                            Text(viewModel.place.detail).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }

                TriggerSection(
                    usesDistance: $viewModel.usesDistance,
                    distance: $viewModel.distance,
                    usesLeadTime: $viewModel.usesLeadTime,
                    leadTime: $viewModel.leadTime,
                    distanceChoices: viewModel.distanceChoices,
                    system: viewModel.system
                )

                savingSection

                if viewModel.mode == .edit {
                    Section {
                        Button("Delete Alarm", role: .destructive, action: viewModel.delete)
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) { confirmation }
            .interactiveDismissDisabled(viewModel.isWorking)
            .navigationDestination(isPresented: $viewModel.isOfferingPro) {
                ProView(access: pro) { viewModel.proUnlocked() }
            }
        }
    }

    private var title: LocalizedStringKey {
        switch viewModel.mode {
        case .instant: "Set Alarm"
        case .save: "Save Alarm"
        case .edit: "Edit Alarm"
        }
    }

    private var savingSection: some View {
        Section {
            if viewModel.mode == .instant {
                Toggle("Save this place", isOn: Binding(
                    get: { viewModel.isSaving },
                    set: { isOn in withAnimation { viewModel.setSaving(isOn) } }
                ))
                    .accessibilityIdentifier("save-place")
            }
            if viewModel.isSaving {
                Picker("Save as", selection: Binding(
                    get: { viewModel.kind },
                    set: { viewModel.setKind($0) }
                )) {
                    Text("Home").tag(PlaceKind.home)
                    Text("Office").tag(PlaceKind.office)
                    Group {
                        if viewModel.otherNeedsPro { Text("Other (Pro)") } else { Text("Other") }
                    }
                    .tag(PlaceKind.custom)
                }
                .accessibilityIdentifier("save-as")
                if viewModel.kind == .custom {
                    TextField("Name", text: $viewModel.customName)
                }
            }
        } footer: {
            if viewModel.replacesSavedPlace {
                switch viewModel.kind {
                case .home: Text("This replaces your current Home.")
                case .office: Text("This replaces your current Office.")
                case .custom: EmptyView()
                }
            }
        }
    }

    private var confirmation: some View {
        VStack(spacing: 10) {
            if let problem = viewModel.problem {
                VStack(spacing: 6) {
                    Label {
                        Text(AlarmText.problem(problem, system: viewModel.system))
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    }
                    if problem.isFixedInSettings { OpenSettingsButton() }
                }
                .font(.subheadline)
            } else if let title = viewModel.replacedTitle {
                Text("This replaces your active alarm for \(title).")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else if viewModel.isVolumeTooLow {
                Label("Your volume is low. Turn it up so the alarm can wake you.", systemImage: "speaker.wave.1")
                    .font(.subheadline)
            }

            Button(action: viewModel.confirm) {
                Group {
                    if viewModel.isWorking {
                        ProgressView().accessibilityLabel("Starting alarm")
                    } else if viewModel.mode == .instant {
                        Text("Start Alarm")
                    } else {
                        Text("Save")
                    }
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.brandFill)
            .controlSize(.large)
            .disabled(!viewModel.canConfirm)
            .accessibilityIdentifier("confirm-alarm")
        }
        .padding()
        .background(.bar)
    }
}

/// The two triggers, shared by the alarm sheet and Settings.
struct TriggerSection: View {
    @Binding var usesDistance: Bool
    @Binding var distance: Double
    @Binding var usesLeadTime: Bool
    @Binding var leadTime: TimeInterval
    let distanceChoices: [Double]
    let system: DistanceSystem
    var title: LocalizedStringKey = "Wake me"

    var body: some View {
        Section {
            Toggle("By distance", isOn: $usesDistance.animation())
            if usesDistance {
                Picker("Distance before", selection: $distance) {
                    ForEach(distanceChoices, id: \.self) { meters in
                        Text(TripText.distance(meters, system: system)).tag(meters)
                    }
                }
            }
            Toggle("By time", isOn: $usesLeadTime.animation())
                .accessibilityIdentifier("by-time")
            if usesLeadTime {
                Picker("Time before", selection: $leadTime) {
                    ForEach(AppPreferences.leadTimePresets, id: \.self) { seconds in
                        Text(TripText.duration(seconds)).tag(seconds)
                    }
                }
            }
        } header: {
            Text(title)
        } footer: {
            if usesDistance && usesLeadTime {
                Text("Whichever comes first rings.")
            } else if !usesDistance && !usesLeadTime {
                Text("Choose distance, time or both.")
            }
        }
    }
}

private struct PlaceMap: View {
    let place: Place
    let radius: Double?

    var body: some View {
        let center = CLLocationCoordinate2D(
            latitude: place.coordinate.latitude,
            longitude: place.coordinate.longitude
        )
        let span = max(radius ?? 0, 400) * 3
        Map(
            position: .constant(.region(MKCoordinateRegion(
                center: center, latitudinalMeters: span, longitudinalMeters: span
            ))),
            interactionModes: []
        ) {
            Marker(place.name, coordinate: center)
            if let radius {
                MapCircle(center: center, radius: radius)
                    .foregroundStyle(Color.brand.opacity(0.2))
                    .stroke(Color.brand, lineWidth: 1)
            }
        }
        .frame(height: 150)
        .accessibilityHidden(true)
    }
}
