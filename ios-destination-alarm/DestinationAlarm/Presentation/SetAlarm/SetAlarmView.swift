import MapKit
import SwiftUI

struct SetAlarmView: View {
    @State private var viewModel: SetAlarmViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var isMovingPin = false
    private let pro: ProAccess
    private let places: any PlaceSearching
    private let tracker: any LocationTracking
    private let permissions: any PermissionProviding

    init(
        draft: AlarmDraft,
        library: AlarmLibrary,
        trips: TripController,
        preferences: AppPreferences,
        pro: ProAccess,
        places: any PlaceSearching,
        tracker: any LocationTracking,
        permissions: any PermissionProviding,
        onStarted: @escaping () -> Void,
        onSaved: @escaping () -> Void
    ) {
        self.pro = pro
        self.places = places
        self.tracker = tracker
        self.permissions = permissions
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
                    Button { isMovingPin = true } label: {
                        PlaceMap(place: viewModel.place, radius: viewModel.usesDistance ? viewModel.distance : nil)
                            .allowsHitTesting(false)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .listRowInsets(EdgeInsets())
                    .accessibilityLabel("Choose on map")
                    .accessibilityIdentifier("move-pin")
                    PlaceHeader(place: viewModel.place)
                }
                .disabled(viewModel.isWorking)

                TriggerSection(
                    usesDistance: $viewModel.usesDistance,
                    distance: $viewModel.distance,
                    usesLeadTime: $viewModel.usesLeadTime,
                    leadTime: $viewModel.leadTime,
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
            // Dragging the map must not close the sheet.
            .interactiveDismissDisabled(viewModel.isWorking || isMovingPin)
            .navigationDestination(isPresented: $isMovingPin) {
                MapPickerView(
                    places: places,
                    tracker: tracker,
                    permissions: permissions,
                    original: viewModel.place
                ) { place in
                    viewModel.movePin(to: place)
                    isMovingPin = false
                }
            }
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
    let system: DistanceSystem
    var title: LocalizedStringKey = "Wake me"

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Section {
            Toggle("By time", isOn: $usesLeadTime.animation())
                .accessibilityIdentifier("by-time")
            if usesLeadTime {
                timeControl
                    .accessibilityIdentifier("time-before")
            }
            Toggle("By distance", isOn: $usesDistance.animation())
                .accessibilityIdentifier("by-distance")
            if usesDistance {
                distanceControl
                    .accessibilityIdentifier("distance-choice")
            }
        } header: {
            Text(title)
        } footer: {
            if usesDistance && usesLeadTime {
                Text("Whichever comes first rings.")
            } else if !usesDistance && !usesLeadTime {
                Text("Choose time, distance or both.")
            }
        }
    }

    @ViewBuilder
    private var distanceControl: some View {
        if typeSize.isAccessibilitySize {
            Menu {
                ForEach(distanceChoices, id: \.self) { meters in
                    Button(TripText.distance(meters, system: system)) { distance = meters }
                }
            } label: {
                choiceLabel(
                    title: "Distance before",
                    value: TripText.distance(distance, system: system)
                )
            }
            .tint(.primary)
        } else {
            Picker("Distance before", selection: $distance) {
                ForEach(distanceChoices, id: \.self) { meters in
                    Text(TripText.distance(meters, system: system)).tag(meters)
                }
            }
        }
    }

    /// Presets, plus the current value when it is not one of them.
    private var distanceChoices: [Double] {
        let presets = system.presets
        return presets.contains(distance) ? presets : (presets + [distance]).sorted()
    }

    @ViewBuilder
    private var timeControl: some View {
        if typeSize.isAccessibilitySize {
            Menu {
                ForEach(timeChoices, id: \.self) { seconds in
                    Button(TripText.duration(seconds)) { leadTime = seconds }
                }
            } label: {
                choiceLabel(title: "Time before", value: TripText.duration(leadTime))
            }
            .tint(.primary)
        } else {
            Picker("Time before", selection: $leadTime) {
                ForEach(timeChoices, id: \.self) { seconds in
                    Text(TripText.duration(seconds)).tag(seconds)
                }
            }
        }
    }

    private var timeChoices: [TimeInterval] {
        TriggerLimits.menuLeadTime.contains(leadTime)
            ? TriggerLimits.menuLeadTime
            : (TriggerLimits.menuLeadTime + [leadTime]).sorted()
    }

    private func choiceLabel(title: LocalizedStringKey, value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                Text(value)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.up.chevron.down")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
        }
        .foregroundStyle(.primary)
    }
}

/// Name and address use the full card width. The map above opens the pin picker.
private struct PlaceHeader: View {
    let place: Place

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(place.name).font(.headline)
            if !place.detail.isEmpty {
                Text(place.detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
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
