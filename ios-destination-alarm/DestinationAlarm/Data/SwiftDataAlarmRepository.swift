import Foundation
import SwiftData
import WidgetKit

@MainActor
final class SwiftDataAlarmRepository: AlarmRepository {
    private let context: ModelContext

    init(container: ModelContainer) {
        context = ModelContext(container)
    }

    func all() throws -> [PlaceAlarm] {
        try context.fetch(FetchDescriptor<AlarmRecord>()).compactMap(Self.toDomain)
    }

    func save(_ alarm: PlaceAlarm) throws {
        let record = try find(alarm.id) ?? {
            let new = AlarmRecord(id: alarm.id, createdAt: alarm.createdAt)
            context.insert(new)
            return new
        }()
        record.kindRaw = alarm.kind.rawValue
        record.customName = alarm.customName
        record.placeName = alarm.place.name
        record.placeDetail = alarm.place.detail
        record.latitude = alarm.place.coordinate.latitude
        record.longitude = alarm.place.coordinate.longitude
        record.triggerDistance = alarm.trigger.distance
        record.triggerLeadTime = alarm.trigger.leadTime
        record.isSaved = alarm.isSaved
        record.isOn = alarm.isOn
        record.backupDate = alarm.backupDate
        try context.save()
    }

    func delete(id: UUID) throws {
        guard let record = try find(id) else { return }
        context.delete(record)
        try context.save()
    }

    private func find(_ id: UUID) throws -> AlarmRecord? {
        var descriptor = FetchDescriptor<AlarmRecord>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    private static func toDomain(_ record: AlarmRecord) -> PlaceAlarm? {
        guard let trigger = AlarmTrigger(distance: record.triggerDistance, leadTime: record.triggerLeadTime) else {
            return nil
        }
        return PlaceAlarm(
            id: record.id,
            kind: PlaceKind(rawValue: record.kindRaw) ?? .custom,
            customName: record.customName,
            place: Place(
                name: record.placeName,
                detail: record.placeDetail,
                coordinate: Coordinate(latitude: record.latitude, longitude: record.longitude)
            ),
            trigger: trigger,
            isSaved: record.isSaved,
            isOn: record.isOn,
            backupDate: record.backupDate,
            createdAt: record.createdAt
        )
    }
}

@MainActor
struct WidgetCenterRefresher: WidgetRefreshing {
    func refresh() {
        WidgetCenter.shared.reloadAllTimelines()
    }
}
