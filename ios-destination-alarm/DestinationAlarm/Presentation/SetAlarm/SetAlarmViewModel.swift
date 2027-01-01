import AVFoundation
import Foundation
import Observation

@MainActor
@Observable
final class SetAlarmViewModel {
    enum Mode: Equatable { case instant, save, edit }

    let mode: Mode
    private(set) var place: Place
    let system: DistanceSystem

    var usesDistance: Bool
    var distance: Double
    var usesLeadTime: Bool
    var leadTime: TimeInterval
    private(set) var isSaving: Bool
    private(set) var kind: PlaceKind
    /// Shows the Pro page inside the alarm sheet.
    var isOfferingPro = false
    var customName: String

    private(set) var isWorking = false
    private(set) var problem: StartProblem?

    private let existing: PlaceAlarm?
    private let library: AlarmLibrary
    private let trips: TripController
    private let pro: ProAccess
    private let onStarted: () -> Void
    private let onSaved: () -> Void

    init(
        draft: AlarmDraft,
        library: AlarmLibrary,
        trips: TripController,
        preferences: AppPreferences,
        pro: ProAccess,
        onStarted: @escaping () -> Void,
        onSaved: @escaping () -> Void
    ) {
        self.library = library
        self.trips = trips
        self.pro = pro
        self.onStarted = onStarted
        self.onSaved = onSaved
        system = preferences.system

        switch draft {
        case .new(let place, let purpose):
            existing = nil
            self.place = place
            usesDistance = preferences.usesDistance
            distance = preferences.startingDistance
            usesLeadTime = preferences.usesLeadTime || !preferences.usesDistance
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

    var otherNeedsPro: Bool { !pro.canSave(.custom, editing: existing) }

    /// Without Pro, saving uses whichever of Home and Office is free. When both are taken
    /// it offers Pro, rather than quietly replacing one of them.
    func setSaving(_ isOn: Bool) {
        guard isOn, otherNeedsPro else {
            isSaving = isOn
            return
        }
        let unused = [PlaceKind.home, .office].first { kind in !library.saved.contains { $0.kind == kind } }
        if let unused {
            kind = unused
            isSaving = true
        } else {
            isOfferingPro = true
        }
    }

    func setKind(_ newKind: PlaceKind) {
        if pro.canSave(newKind, editing: existing) {
            kind = newKind
        } else {
            isOfferingPro = true
        }
    }

    /// The alarm keeps its own name if the user typed one.
    func movePin(to newPlace: Place) {
        if customName == place.name { customName = newPlace.name }
        place = newPlace
        problem = nil
    }

    /// Finishes what the user was doing when Pro was offered.
    func proUnlocked() {
        isSaving = true
        kind = .custom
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
        alarm.place = place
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
