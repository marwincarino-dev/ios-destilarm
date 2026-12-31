import SwiftUI

struct HomeView: View {
    @State private var viewModel: HomeViewModel

    private let onSearch: () -> Void
    private let onAddSaved: (PlaceKind) -> Void
    private let onEdit: (PlaceAlarm) -> Void
    private let onShowTrip: () -> Void
    private let onSettings: () -> Void
    private let onShowPro: () -> Void

    init(
        library: AlarmLibrary,
        trips: TripController,
        preferences: AppPreferences,
        pro: ProAccess,
        onSearch: @escaping () -> Void,
        onAddSaved: @escaping (PlaceKind) -> Void,
        onEdit: @escaping (PlaceAlarm) -> Void,
        onShowTrip: @escaping () -> Void,
        onSettings: @escaping () -> Void,
        onShowPro: @escaping () -> Void
    ) {
        _viewModel = State(wrappedValue: HomeViewModel(
            library: library, trips: trips, preferences: preferences, pro: pro
        ))
        self.onSearch = onSearch
        self.onAddSaved = onAddSaved
        self.onEdit = onEdit
        self.onShowTrip = onShowTrip
        self.onSettings = onSettings
        self.onShowPro = onShowPro
    }

    var body: some View {
        List {
            if let trip = viewModel.trip {
                Section {
                    Button(action: onShowTrip) {
                        TripCard(trip: trip, system: viewModel.system)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Shows the active alarm")
                    .accessibilityIdentifier("trip-card")
                } footer: {
                    Text("You can lock your phone. Do not swipe TripAlarm closed in the app switcher.")
                }
            }

            Section {
                Button(action: onSearch) {
                    Label("Where to?", systemImage: "magnifyingglass")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("where-to")
            }

            Section {
                ForEach(viewModel.alarms) { alarm in
                    SavedAlarmRow(
                        alarm: alarm,
                        system: viewModel.system,
                        isOn: Binding(
                            get: { viewModel.isOn(alarm) },
                            set: { viewModel.setOn($0, alarm: alarm) }
                        ),
                        onTap: { viewModel.isOn(alarm) ? onShowTrip() : onEdit(alarm) }
                    )
                    .swipeActions {
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            viewModel.delete(alarm)
                        }
                    }
                }
                ForEach(viewModel.missingKinds, id: \.self) { kind in
                    AddPlaceRow(kind: kind) { onAddSaved(kind) }
                }
                AddPlaceRow(kind: .custom, needsPro: !viewModel.canAdd(.custom)) {
                    viewModel.canAdd(.custom) ? onAddSaved(.custom) : onShowPro()
                }
                .accessibilityIdentifier("add-place")
            } header: {
                Text("Saved alarms")
            } footer: {
                Text("Switch one on when your trip starts. It switches itself off after it rings.")
            }
        }
        .navigationTitle("TripAlarm")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Settings", systemImage: "gearshape", action: onSettings)
                    .accessibilityIdentifier("settings")
            }
        }
        .alert(
            "Alarm not started",
            isPresented: Binding(
                get: { viewModel.problem != nil },
                set: { if !$0 { viewModel.problem = nil } }
            ),
            presenting: viewModel.problem
        ) { problem in
            if problem.isFixedInSettings { OpenSettingsButton() }
            Button("OK", role: .cancel) {}
        } message: { problem in
            Text(AlarmText.problem(problem, system: viewModel.system))
        }
    }
}

private struct SavedAlarmRow: View {
    let alarm: PlaceAlarm
    let system: DistanceSystem
    @Binding var isOn: Bool
    let onTap: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onTap) {
                HStack(spacing: 12) {
                    PlaceIcon(kind: alarm.kind)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(alarm.title).font(.headline)
                        Text(AlarmText.trigger(alarm.trigger, system: system))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("saved-alarm")

            Toggle(alarm.title, isOn: $isOn)
                .labelsHidden()
        }
        .frame(minHeight: 44)
    }
}

private struct AddPlaceRow: View {
    let kind: PlaceKind
    var needsPro = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Label {
                    switch kind {
                    case .home: Text("Set Home")
                    case .office: Text("Set Office")
                    case .custom: Text("Add another place")
                    }
                } icon: {
                    Image(systemName: kind == .custom ? "plus" : kind.symbolName)
                }
                if needsPro {
                    Spacer(minLength: 8)
                    Text("Pro")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.brand.opacity(0.15), in: .capsule)
                }
            }
        }
        .frame(minHeight: 44)
    }
}

struct PlaceIcon: View {
    let kind: PlaceKind

    var body: some View {
        Image(systemName: kind.symbolName)
            .foregroundStyle(.tint)
            .frame(width: 28)
            .accessibilityHidden(true)
    }
}

private struct TripCard: View {
    let trip: ActiveTrip
    let system: DistanceSystem

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Label("Alarm on", systemImage: "alarm.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.tint)
                Text(trip.alarm.title).font(.title2.bold())
                TripProgressText(trip: trip, system: system)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward")
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

struct TripProgressText: View {
    let trip: ActiveTrip
    let system: DistanceSystem

    var body: some View {
        if trip.isSearchingForSignal {
            Text("Looking for your location…")
        } else if let distance = trip.distance {
            if let time = trip.timeRemaining {
                Text("\(TripText.distance(distance, system: system)) left, about \(TripText.duration(time))")
            } else {
                Text("\(TripText.distance(distance, system: system)) left")
            }
        } else {
            Text("Looking for your location…")
        }
    }
}
