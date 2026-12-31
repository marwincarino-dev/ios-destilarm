import AppIntents
import SwiftUI
import WidgetKit

@main
struct TripAlarmWidgetBundle: WidgetBundle {
    var body: some Widget {
        SingleAlarmWidget()
        SavedAlarmsWidget()
        TripActivityWidget()
    }
}

// MARK: Data

struct AlarmsEntry: TimelineEntry {
    let date: Date
    let alarms: [AlarmSummary]
    let system: DistanceSystem
    var isLocked = !AppGroup.defaults.bool(forKey: AppGroup.proKey)

    static func current(limit: Int = 3) -> AlarmsEntry {
        AlarmsEntry(date: .now, alarms: Array(AlarmSummary.loadSaved().prefix(limit)), system: storedSystem)
    }

    static var storedSystem: DistanceSystem {
        let stored = AppGroup.defaults.string(forKey: "units").flatMap(UnitPreference.init)
        return .resolve(stored ?? .automatic)
    }

    static let sample = AlarmsEntry(
        date: .now,
        alarms: [
            AlarmSummary(id: UUID(), kind: .home, customName: "", triggerDistance: 500, triggerLeadTime: nil, isOn: false),
            AlarmSummary(id: UUID(), kind: .office, customName: "", triggerDistance: 1_000, triggerLeadTime: 300, isOn: true),
        ],
        system: .metric,
        isLocked: false
    )
}

struct SavedAlarmEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Saved Alarm"
    static let defaultQuery = SavedAlarmQuery()

    let id: UUID
    let title: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(title)") }
}

struct SavedAlarmQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [SavedAlarmEntity] {
        try await suggestedEntities().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [SavedAlarmEntity] {
        AlarmSummary.loadSaved().map { SavedAlarmEntity(id: $0.id, title: $0.title) }
    }
}

struct ChooseAlarmIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Choose Alarm"

    @Parameter(title: "Alarm")
    var alarm: SavedAlarmEntity?
}

struct SingleAlarmProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> AlarmsEntry { .sample }

    func snapshot(for configuration: ChooseAlarmIntent, in context: Context) async -> AlarmsEntry {
        let entry = entry(for: configuration)
        return context.isPreview && (entry.isLocked || entry.alarms.isEmpty) ? .sample : entry
    }

    func timeline(for configuration: ChooseAlarmIntent, in context: Context) async -> Timeline<AlarmsEntry> {
        Timeline(entries: [entry(for: configuration)], policy: .never)
    }

    private func entry(for configuration: ChooseAlarmIntent) -> AlarmsEntry {
        let all = AlarmSummary.loadSaved()
        let chosen = configuration.alarm.map { choice in all.filter { $0.id == choice.id } } ?? Array(all.prefix(1))
        return AlarmsEntry(date: .now, alarms: chosen, system: AlarmsEntry.storedSystem)
    }
}

struct SavedAlarmsProvider: TimelineProvider {
    func placeholder(in context: Context) -> AlarmsEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (AlarmsEntry) -> Void) {
        let entry = AlarmsEntry.current()
        completion(context.isPreview && (entry.isLocked || entry.alarms.isEmpty) ? .sample : entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<AlarmsEntry>) -> Void) {
        completion(Timeline(entries: [.current()], policy: .never))
    }
}

// MARK: Widgets

struct SingleAlarmWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(
            kind: "SingleAlarm",
            intent: ChooseAlarmIntent.self,
            provider: SingleAlarmProvider()
        ) { entry in
            Group {
                if entry.isLocked { LockedView() } else { SingleAlarmView(entry: entry) }
            }
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Saved Alarm")
        .description("Switch one saved alarm on or off. Needs TripAlarm Pro.")
        .supportedFamilies([.systemSmall])
    }
}

struct SavedAlarmsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SavedAlarms", provider: SavedAlarmsProvider()) { entry in
            Group {
                if entry.isLocked { LockedView() } else { SavedAlarmsView(entry: entry) }
            }
                .containerBackground(.background, for: .widget)
        }
        .configurationDisplayName("Saved Alarms")
        .description("Switch saved alarms on or off, or start a new one. Needs TripAlarm Pro.")
        .supportedFamilies([.systemMedium])
    }
}

private struct AlarmToggle: View {
    let alarm: AlarmSummary

    var body: some View {
        Group {
            if alarm.isOn {
                Toggle(isOn: true, intent: EndTripIntent()) { label }
            } else {
                Toggle(isOn: false, intent: StartSavedAlarmIntent(alarmID: alarm.id)) { label }
            }
        }
        .toggleStyle(WidgetSwitchStyle())
    }

    private var label: Text { Text(alarm.title) }
}

/// Widgets cannot render the system switch, so this draws one from plain shapes.
private struct WidgetSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Capsule()
            .fill(configuration.isOn ? AnyShapeStyle(Color.brand) : AnyShapeStyle(.secondary.opacity(0.35)))
            .frame(width: 50, height: 30)
            .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                Circle().fill(.white).padding(3)
            }
            .widgetAccentable(configuration.isOn)
            .contentShape(.rect)
            .accessibilityRepresentation {
                Toggle(isOn: configuration.$isOn) { configuration.label }
            }
    }
}

private struct SingleAlarmView: View {
    let entry: AlarmsEntry

    var body: some View {
        if let alarm = entry.alarms.first {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Image(systemName: alarm.kind.symbolName)
                        .font(.title2)
                        .foregroundStyle(Color.brand)
                        .widgetAccentable()
                        .accessibilityHidden(true)
                    Spacer()
                    AlarmToggle(alarm: alarm)
                }
                Spacer(minLength: 0)
                Text(alarm.title).font(.headline).lineLimit(2)
                Group {
                    if alarm.isOn {
                        Text("Alarm on")
                    } else {
                        Text(alarm.triggerSummary(system: entry.system))
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetURL(alarm.isOn ? AppLink.trip : nil)
        } else {
            EmptyAlarmsView()
                .widgetURL(AppLink.newAlarm)
        }
    }
}

private struct SavedAlarmsView: View {
    let entry: AlarmsEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(entry.alarms) { alarm in
                HStack(spacing: 8) {
                    Image(systemName: alarm.kind.symbolName)
                        .foregroundStyle(Color.brand)
                        .widgetAccentable()
                        .frame(width: 22)
                        .accessibilityHidden(true)
                    Text(alarm.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Spacer(minLength: 4)
                    AlarmToggle(alarm: alarm)
                }
            }
            if entry.alarms.count < 3 { Spacer(minLength: 0) }
            Link(destination: AppLink.newAlarm) {
                Label("New alarm", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.brand)
                    .frame(maxWidth: .infinity, minHeight: 28)
                    .background(Color.brand.opacity(0.15), in: .capsule)
            }
        }
    }
}

private struct LockedView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "lock.fill")
                .font(.title2)
                .foregroundStyle(Color.brand)
                .widgetAccentable()
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            Text("Unlock with Pro").font(.headline)
            Text("Tap to see what is included").font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .widgetURL(AppLink.pro)
    }
}

private struct EmptyAlarmsView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: "alarm")
                .font(.title2)
                .foregroundStyle(Color.brand)
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            Text("No saved alarms").font(.headline)
            Text("Tap to set one").font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension AlarmSummary {
    func triggerSummary(system: DistanceSystem) -> LocalizedStringResource {
        TriggerText.summary(distance: triggerDistance, leadTime: triggerLeadTime, system: system)
    }
}
