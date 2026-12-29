import AVFoundation
import Foundation
import Observation

@MainActor
@Observable
final class SetAlarmViewModel {
    enum Mode: Equatable { case instant, save, edit }

    let mode: Mode
    let place: Place
    let system: DistanceSystem

    var usesDistance: Bool
    var distance: Double
    var usesLeadTime: Bool
    var leadTime: TimeInterval
    var isSaving: Bool
    var kind: PlaceKind
    var customName: String

    private(set) var isWorking = false
    private(set) var problem: StartProblem?

    private let existing: PlaceAlarm?
    private let library: AlarmLibrary
    private let trips: TripController
    private let onStarted: () -> Void
    private let onSaved: () -> Void

    init(
        draft: AlarmDraft,
        library: AlarmLibrary,
        trips: TripController,
        preferences: AppPreferences,
        onStarted: @escaping () -> Void,
        onSaved: @escaping () -> Void
    ) {
        self.library = library
        self.trips = trips
        self.onStarted = onStarted
        self.onSaved = onSaved
        system = preferences.system

        switch draft {
        case .new(let place, let purpose):
            existing = nil
            self.place = place
            usesDistance = preferences.usesDistance || !preferences.usesLeadTime
            distance = preferences.startingDistance
            usesLeadTime = preferences.usesLeadTime
            leadTime = preferences.defaultLeadTime
            customName = place.name
            switch purpose {
            case .instant:
                mode = .instant
                isSaving = false
                kind = .custom
            case .save(let chosen):
                mode = .save
                isSaving = true
                kind = chosen
            }
        case .edit(let alarm):
            existing = alarm
            mode = .edit
            place = alarm.place
            usesDistance = alarm.trigger.distance != nil
            distance = alarm.trigger.distance ?? preferences.startingDistance
            usesLeadTime = alarm.trigger.leadTime != nil
            leadTime = alarm.trigger.leadTime ?? preferences.defaultLeadTime
            isSaving = true
            kind = alarm.kind
            customName = alarm.customName.isEmpty ? alarm.place.name : alarm.customName
        }
    }

    /// Presets, plus the current value if it came from another unit system.
    var distanceChoices: [Double] {
        let presets = system.presets
        return presets.contains(distance) ? presets : (presets + [distance]).sorted()
    }

    var trigger: AlarmTrigger? {
        AlarmTrigger(distance: usesDistance ? distance : nil, leadTime: usesLeadTime ? leadTime : nil)
    }

    var canConfirm: Bool {
        let hasName = !isSaving || kind != .custom || !trimmedName.isEmpty
        return trigger != nil && hasName && !isWorking
    }

    /// The trip a new one would replace.
    var replacedTitle: String? {
        mode == .instant ? trips.trip?.alarm.title : nil
    }

    var replacesSavedPlace: Bool {
        guard isSaving, kind != .custom else { return false }
        return library.saved.contains { $0.kind == kind && $0.id != existing?.id }
    }

    /// Before iOS 26 the alarm plays at media volume, so a low setting could be missed.
    var isVolumeTooLow: Bool {
        if #available(iOS 26.0, *) { return false }
        return mode == .instant && AVAudioSession.sharedInstance().outputVolume < 0.4
    }

    func confirm() {
        guard canConfirm, let trigger else { return }
        var alarm = existing ?? PlaceAlarm(
            id: UUID(),
            kind: .custom,
            customName: "",
            place: place,
            trigger: trigger,
            isSaved: false,
            createdAt: .now
        )
        alarm.trigger = trigger
        alarm.isSaved = isSaving
        alarm.kind = isSaving ? kind : .custom
        alarm.customName = isSaving && kind == .custom ? trimmedName : ""
        problem = nil

        if mode != .instant {
            do {
                try library.save(alarm)
                onSaved()
            } catch {
                problem = .alarmFailed
            }
            return
        }
        isWorking = true
        Task {
            defer { isWorking = false }
            do throws(StartProblem) {
                try await trips.start(alarm)
                onStarted()
            } catch {
                problem = error
            }
        }
    }

    func delete() {
        guard let existing else { return }
        try? library.delete(id: existing.id)
        onSaved()
    }

    private var trimmedName: String {
        customName.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
