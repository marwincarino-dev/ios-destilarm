import Foundation
import Observation

/// The user's alarms, kept in step with storage and the widgets.
@MainActor
@Observable
final class AlarmLibrary {
    private(set) var saved: [PlaceAlarm] = []

    @ObservationIgnored private let repository: any AlarmRepository
    @ObservationIgnored private let widgets: any WidgetRefreshing

    init(repository: any AlarmRepository, widgets: any WidgetRefreshing) {
        self.repository = repository
        self.widgets = widgets
        reload()
    }

    /// The alarm that was on when the app last ran, saved or instant.
    func storedActiveAlarm() -> PlaceAlarm? {
        (try? repository.all())?.first(where: \.isOn)
    }

    func alarm(id: UUID) -> PlaceAlarm? {
        saved.first { $0.id == id }
    }

    /// Saves an alarm. There is one Home and one Office, so a new one replaces the old.
    func save(_ alarm: PlaceAlarm) throws {
        if alarm.isSaved, alarm.kind != .custom {
            for old in saved where old.kind == alarm.kind && old.id != alarm.id {
                try repository.delete(id: old.id)
            }
        }
        try repository.save(alarm)
        reload()
        widgets.refresh()
    }

    /// Records a new backup time without redrawing the widgets.
    func recordBackup(_ alarm: PlaceAlarm) {
        try? repository.save(alarm)
    }

    func delete(id: UUID) throws {
        try repository.delete(id: id)
        reload()
        widgets.refresh()
    }

    /// One trip only: a saved alarm switches off, an instant alarm is removed.
    func finishTrip(_ alarm: PlaceAlarm) {
        // An alarm deleted during its own trip must not come back.
        let isStillSaved = alarm.isSaved && saved.contains { $0.id == alarm.id }
        if isStillSaved {
            var off = self.alarm(id: alarm.id) ?? alarm
            off.isOn = false
            off.backupDate = nil
            try? repository.save(off)
        } else {
            try? repository.delete(id: alarm.id)
        }
        reload()
        widgets.refresh()
    }

    private func reload() {
        let alarms = ((try? repository.all()) ?? []).filter(\.isSaved).sorted { $0.createdAt < $1.createdAt }
        saved = PlaceKind.allCases.flatMap { kind in alarms.filter { $0.kind == kind } }
    }
}
