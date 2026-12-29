import Foundation
import Observation
import OSLog

/// Runs one trip at a time: tracks it, keeps the backup alarm moving, and rings.
@MainActor
@Observable
final class TripController {
    /// How long without a fix before the trip counts as having lost its signal.
    static let signalTimeout: TimeInterval = 45

    /// Distances and times only. Never log where the user is or is going.
    private static let log = Logger(subsystem: "mpsc.destilarm", category: "trip")

    private(set) var trip: ActiveTrip?
    private(set) var startingAlarmID: UUID?
    /// A problem from starting outside a screen that can show it, such as from a widget.
    var reportedProblem: StartProblem?

    @ObservationIgnored private let library: AlarmLibrary
    @ObservationIgnored private let tracker: any LocationTracking
    @ObservationIgnored private let ringer: any AlarmRinging
    @ObservationIgnored private let status: any TripStatusPresenting
    @ObservationIgnored private let permissions: any PermissionProviding
    @ObservationIgnored private let travelTime: any TravelTimeProviding
    @ObservationIgnored private let now: () -> Date

    @ObservationIgnored private var estimator: ArrivalEstimator?
    @ObservationIgnored private var lastSample: LocationSample?
    @ObservationIgnored private var backupTask: Task<Void, Never>?
    @ObservationIgnored private var listeners: [Task<Void, Never>] = []

    init(
        library: AlarmLibrary,
        tracker: any LocationTracking,
        ringer: any AlarmRinging,
        status: any TripStatusPresenting,
        permissions: any PermissionProviding,
        travelTime: any TravelTimeProviding,
        now: @escaping () -> Date = { Date() }
    ) {
        self.library = library
        self.tracker = tracker
        self.ringer = ringer
        self.status = status
        self.permissions = permissions
        self.travelTime = travelTime
        self.now = now
    }

    /// Starts listening for fixes and alarm events, and picks up a trip that was interrupted.
    func activate() {
        guard listeners.isEmpty else { return }
        listeners = [
            Task { [weak self, samples = tracker.samples] in
                for await sample in samples { await self?.process(sample) }
            },
            Task { [weak self, events = ringer.events] in
                for await event in events { self?.handle(event) }
            },
            Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(5))
                    await self?.tick()
                }
            },
        ]
        restore()
    }

    // MARK: Starting and ending

    func start(_ alarm: PlaceAlarm) async throws(StartProblem) {
        guard startingAlarmID == nil else { return }
        startingAlarmID = alarm.id
        defer { startingAlarmID = nil }

        if let problem = await permissions.requestForTrip() { throw problem }
        guard let here = await tracker.currentLocation() else { throw .locationUnavailable }

        let distance = here.coordinate.distance(to: alarm.place.coordinate)
        if TriggerEvaluator.isAlreadyInRange(trigger: alarm.trigger, distance: distance) {
            throw .alreadyInRange(distance: distance)
        }

        await end()
        // An alarm left ringing by an earlier trip would keep this one silent.
        ringer.stopAll()

        var estimator = ArrivalEstimator(destination: alarm.place.coordinate)
        estimator.add(here)
        var active = alarm
        active.isOn = true
        active.backupDate = estimator.backupDate(for: alarm.trigger, at: now())

        do {
            // The backup comes first: a trip must never run without an alarm behind it.
            try await ringer.scheduleBackup(for: active, at: active.backupDate!)
            try library.save(active)
        } catch {
            ringer.stopAll()
            throw .alarmFailed
        }

        begin(active, estimator: estimator, sample: here)
        trip?.distance = distance
        if let trip { status.show(trip) }
        requestHint(from: here.coordinate, to: alarm.place.coordinate)
    }

    /// Cancels the trip, or silences it if it is ringing.
    func end() async {
        guard let current = trip else { return }
        trip = nil
        tracker.stop()
        await settleBackup()
        ringer.stopAll()
        status.end()
        library.finishTrip(current.alarm)
        clear()
    }

    /// Call when the app returns to the foreground, where iOS allows tracking to restart.
    func resumeTracking() {
        guard let trip, !trip.isRinging else { return }
        tracker.start()
        status.show(trip)
    }

    private func restore() {
        guard trip == nil, let alarm = library.storedActiveAlarm() else {
            if trip == nil { status.end() }
            return
        }
        if let backup = alarm.backupDate, backup <= now() {
            // The backup rang while the app was closed, so this trip is over.
            library.finishTrip(alarm)
            status.end()
            return
        }
        begin(alarm, estimator: ArrivalEstimator(destination: alarm.place.coordinate), sample: nil)
        if let trip { status.show(trip) }
    }

    private func begin(_ alarm: PlaceAlarm, estimator: ArrivalEstimator, sample: LocationSample?) {
        self.estimator = estimator
        lastSample = sample
        trip = ActiveTrip(alarm: alarm)
        tracker.start()
    }

    private func clear() {
        estimator = nil
        lastSample = nil
    }

    // MARK: Tracking

    func process(_ sample: LocationSample) async {
        guard var current = trip, !current.isRinging, sample.accuracy >= 0,
              sample.accuracy <= TriggerEvaluator.worstUsableAccuracy,
              lastSample.map({ sample.timestamp > $0.timestamp }) ?? true,
              now().timeIntervalSince(sample.timestamp) < 60
        else { return }

        let alarm = current.alarm
        let previous = lastSample
        lastSample = sample
        estimator?.add(sample)

        current.distance = sample.coordinate.distance(to: alarm.place.coordinate)
        current.timeRemaining = estimator?.timeRemaining(at: now())
        current.isSearchingForSignal = false
        trip = current

        let reason = TriggerEvaluator.evaluate(
            trigger: alarm.trigger,
            destination: alarm.place.coordinate,
            previous: previous,
            current: sample,
            timeRemaining: estimator?.measuredTimeRemaining(at: now())
        )
        if let reason {
            await ring(reason)
            return
        }

        tracker.setPrecision(.suitable(
            distance: current.distance ?? 0,
            trigger: alarm.trigger,
            speed: estimator?.measuredSpeed
        ))
        moveBackupIfNeeded()
        status.show(current)
    }

    /// Notices a lost signal, and a backup time that passed without an event.
    func tick() async {
        guard var current = trip, !current.isRinging else { return }
        if let backup = current.alarm.backupDate, now() >= backup.addingTimeInterval(2) {
            await ring(.backup)
            return
        }
        let isSilent = lastSample.map { now().timeIntervalSince($0.timestamp) > Self.signalTimeout } ?? true
        if isSilent { tracker.setPrecision(.precise) }
        if isSilent != current.isSearchingForSignal {
            current.isSearchingForSignal = isSilent
            trip = current
            status.show(current)
        }
    }

    func handle(_ event: RingerEvent) {
        switch event {
        case .backupFired:
            guard let current = trip, !current.isRinging else { return }
            Self.log.notice("Backup rang, \(Int(current.distance ?? -1), privacy: .public) m left")
            markRinging(current, reason: .backup)
        case .silenced:
            guard let current = trip, current.isRinging else { return }
            trip = nil
            status.end()
            clear()
        }
    }

    // MARK: Ringing

    private func ring(_ reason: RingReason) async {
        guard let current = trip, !current.isRinging else { return }
        Self.log.notice("""
            Rings: \(String(describing: reason), privacy: .public), \
            \(Int(current.distance ?? -1), privacy: .public) m left, \
            \(Int(self.estimator?.measuredTimeRemaining(at: self.now()) ?? -1), privacy: .public) s left, \
            \(self.estimator?.measuredSpeed ?? -1, privacy: .public) m/s
            """)
        // Recorded first so nothing can start a second ring while this one is being scheduled.
        trip?.phase = .ringing(reason)
        await settleBackup()
        await ringer.ring(current.alarm)
        guard trip?.alarm.id == current.alarm.id else {
            // Cancelled while the alarm was being scheduled.
            ringer.stopAll()
            return
        }
        markRinging(current, reason: reason)
    }

    private func markRinging(_ current: ActiveTrip, reason: RingReason) {
        var ringing = current
        ringing.phase = .ringing(reason)
        trip = ringing
        tracker.stop()
        library.finishTrip(current.alarm)
        status.show(ringing)
    }

    // MARK: Backup alarm

    /// Moves the backup when the prediction has shifted enough to matter. While no fixes arrive
    /// this is not called, so the last backup stands and rings.
    private func moveBackupIfNeeded() {
        guard backupTask == nil, let current = trip, let estimator else { return }
        let date = now()
        let target = estimator.backupDate(for: current.alarm.trigger, at: date)
        if let existing = current.alarm.backupDate {
            let shift = target.timeIntervalSince(existing)
            let isImminent = existing.timeIntervalSince(date) < 40
            guard abs(shift) > 60 || (isImminent && shift > 4) else { return }
        }
        backupTask = Task { [weak self] in
            await self?.moveBackup(for: current.alarm, to: target)
            self?.backupTask = nil
        }
    }

    private func moveBackup(for alarm: PlaceAlarm, to date: Date) async {
        do {
            try await ringer.scheduleBackup(for: alarm, at: date)
        } catch {
            return // The previous backup is still in place.
        }
        guard trip?.alarm.id == alarm.id, trip?.isRinging == false else { return }
        trip?.alarm.backupDate = date
        if let updated = trip?.alarm { library.recordBackup(updated) }
    }

    /// Waits for a backup that is being scheduled, so it cannot appear after a cancellation.
    func settleBackup() async {
        await backupTask?.value
        backupTask = nil
    }

    private func requestHint(from start: Coordinate, to end: Coordinate) {
        Task { [weak self, travelTime] in
            guard let seconds = await travelTime.travelTime(from: start, to: end), let self,
                  self.trip?.alarm.place.coordinate == end, self.trip?.isRinging == false
            else { return }
            self.estimator?.setHint(travelTime: seconds, at: self.now())
            self.trip?.timeRemaining = self.estimator?.timeRemaining(at: self.now())
            self.moveBackupIfNeeded()
            if let trip = self.trip { self.status.show(trip) }
        }
    }
}

extension TripController: AlarmIntentHandling {
    func startSavedAlarm(id: UUID) async {
        guard trip?.alarm.id != id, let alarm = library.alarm(id: id) else { return }
        do {
            try await start(alarm)
        } catch {
            reportedProblem = error
        }
    }

    func endTrip() async {
        await end()
    }
}
