import Foundation
import SwiftData

@Model
nonisolated final class AlarmRecord {
    @Attribute(.unique) var id: UUID
    var kindRaw: String
    var customName: String
    var placeName: String
    var placeDetail: String
    var latitude: Double
    var longitude: Double
    var triggerDistance: Double?
    var triggerLeadTime: Double?
    var isSaved: Bool
    var isOn: Bool
    var backupDate: Date?
    var createdAt: Date

    init(id: UUID, createdAt: Date) {
        self.id = id
        self.kindRaw = PlaceKind.custom.rawValue
        self.customName = ""
        self.placeName = ""
        self.placeDetail = ""
        self.latitude = 0
        self.longitude = 0
        self.isSaved = false
        self.isOn = false
        self.createdAt = createdAt
    }
}

nonisolated enum AlarmStore {
    static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema([AlarmRecord.self])
        let configuration: ModelConfiguration
        if inMemory {
            configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        } else if let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.identifier) {
            configuration = ModelConfiguration(schema: schema, url: folder.appending(path: "Destilarm.store"))
        } else {
            configuration = ModelConfiguration(schema: schema)
        }
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}

/// What a widget needs to know about a saved alarm.
nonisolated struct AlarmSummary: Identifiable, Hashable, Sendable {
    let id: UUID
    let kind: PlaceKind
    let customName: String
    let triggerDistance: Double?
    let triggerLeadTime: Double?
    let isOn: Bool

    var title: String { kind.title(customName: customName) }

    /// Reads saved alarms, oldest first, with Home and Office leading.
    static func loadSaved() -> [AlarmSummary] {
        guard let container = try? AlarmStore.makeContainer() else { return [] }
        let context = ModelContext(container)
        let descriptor = FetchDescriptor<AlarmRecord>(
            predicate: #Predicate { $0.isSaved },
            sortBy: [SortDescriptor(\.createdAt)]
        )
        let records = (try? context.fetch(descriptor)) ?? []
        let summaries = records.map {
            AlarmSummary(
                id: $0.id,
                kind: PlaceKind(rawValue: $0.kindRaw) ?? .custom,
                customName: $0.customName,
                triggerDistance: $0.triggerDistance,
                triggerLeadTime: $0.triggerLeadTime,
                isOn: $0.isOn
            )
        }
        return PlaceKind.allCases.flatMap { kind in summaries.filter { $0.kind == kind } }
    }
}
