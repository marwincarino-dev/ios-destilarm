import Foundation
import Testing
@testable import DestinationAlarm

@MainActor
@Suite("Trips")
struct TripControllerTests {
    @Test("An instant alarm rings once and is deleted")
    func instantAlarm() async throws {
        let h = TripHarness()
        let alarm = makeAlarm()
        try await h.start(alarm, metersAway: 3_000)
        #expect(h.repository.alarms[alarm.id]?.isOn == true)
        #expect(h.tracker.isRunning)

        for step in 1...12 { await h.move(to: 3_000 - Double(step) * 200, after: 10) }
        #expect(h.ringer.rung.isEmpty)
        await h.move(to: 450, after: 10)
        await h.move(to: 400, after: 5)

        #expect(h.ringer.rung == [alarm.id])
        #expect(h.trips.trip?.phase == .ringing(.distance))
        #expect(h.repository.alarms.isEmpty)
        #expect(!h.tracker.isRunning)

        await h.trips.end()
        #expect(h.trips.trip == nil)
        #expect(h.status.last == nil)
    }

    @Test("A saved alarm switches itself off and stays saved")
    func savedAlarm() async throws {
        let alarm = makeAlarm(kind: .office, isSaved: true)
        let h = TripHarness(existing: [alarm])
        await h.trips.startSavedAlarm(id: alarm.id)
        #expect(h.trips.reportedProblem == .locationUnavailable)

        try await h.start(alarm, metersAway: 3_000)
        #expect(h.library.saved.first?.isOn == true)
        await h.move(to: 480, after: 120)
        #expect(h.ringer.rung == [alarm.id])
        #expect(h.library.saved.map(\.isOn) == [false])
        #expect(h.library.saved.first?.backupDate == nil)
    }

    @Test("Time-based trips ring with about the chosen time left")
    func timeTrigger() async throws {
        let h = TripHarness()
        try await h.start(makeAlarm(distance: nil, leadTime: 300), metersAway: 12_000)
        var distance = 12_000.0
        while h.ringer.rung.isEmpty && distance > 0 {
            distance -= 20 * 5
            await h.move(to: distance, after: 5)
        }
        #expect(h.trips.trip?.phase == .ringing(.time))
        #expect(abs(distance - 6_000) < 400)
    }

    @Test("Starting too close is refused with the distance, and nothing is left behind")
    func alreadyInRange() async throws {
        let h = TripHarness()
        await #expect {
            try await h.start(makeAlarm(), metersAway: 300)
        } throws: { error in
            guard case .alreadyInRange(let distance)? = error as? StartProblem else { return false }
            return abs(distance - 300) < 1
        }
        #expect(h.trips.trip == nil)
        #expect(h.repository.alarms.isEmpty)
        #expect(h.ringer.backup == nil)
    }

    @Test("A trip never starts without permission or a backup alarm")
    func startFailures() async throws {
        let h = TripHarness()
        h.permissions.problem = .alarmsDenied
        await #expect(throws: StartProblem.alarmsDenied) { try await h.start(makeAlarm(), metersAway: 3_000) }
        h.permissions.problem = nil
        h.ringer.shouldFail = true
        await #expect(throws: StartProblem.alarmFailed) { try await h.start(makeAlarm(), metersAway: 3_000) }
        #expect(h.trips.trip == nil)
        #expect(!h.tracker.isRunning)
        #expect(h.repository.alarms.isEmpty)
    }

    @Test("The backup follows the trip while fixes arrive, and rings when they stop")
    func lostSignal() async throws {
        let h = TripHarness()
        let alarm = makeAlarm()
        try await h.start(alarm, metersAway: 10_000)
        var distance = 10_000.0
        for _ in 1...24 {
            distance -= 100
            await h.move(to: distance, after: 5)
        }
        let backup = try #require(h.ringer.backup)
        #expect(h.repository.alarms[alarm.id]?.backupDate == backup)
        let arrival = h.time + distance / 20
        #expect(backup < arrival)
        #expect(backup > h.time + 200)

        await h.wait(50)
        #expect(h.trips.trip?.isSearchingForSignal == true)
        #expect(h.ringer.backup == backup)
        #expect(h.ringer.rung.isEmpty)

        await h.wait(backup.timeIntervalSince(h.time) + 3)
        #expect(h.trips.trip?.phase == .ringing(.backup))
        #expect(h.repository.alarms.isEmpty)
    }

    @Test("A long stop keeps pushing the backup back instead of ringing")
    func longStop() async throws {
        let h = TripHarness()
        try await h.start(makeAlarm(), metersAway: 2_000)
        for _ in 1...240 {
            await h.move(to: 2_000, after: 5)
            await h.wait(0)
        }
        #expect(h.ringer.rung.isEmpty)
        #expect(try #require(h.ringer.backup) > h.time)
        // Rescheduling on every fix would drain the battery.
        #expect(h.ringer.backupHistory.count < 60)
    }

    @Test("The system announcing the backup ends the trip without ringing twice")
    func backupEvent() async throws {
        let h = TripHarness()
        let alarm = makeAlarm(kind: .home, isSaved: true)
        try h.library.save(alarm)
        try await h.start(alarm, metersAway: 3_000)
        h.trips.handle(.backupFired)
        #expect(h.trips.trip?.phase == .ringing(.backup))
        #expect(h.ringer.rung.isEmpty)
        #expect(h.library.saved.map(\.isOn) == [false])
        h.trips.handle(.silenced)
        #expect(h.trips.trip == nil)
    }

    @Test("Cancelling removes every alarm")
    func cancel() async throws {
        let h = TripHarness()
        try await h.start(makeAlarm(), metersAway: 3_000)
        await h.trips.end()
        #expect(h.trips.trip == nil)
        #expect(h.ringer.backup == nil)
        #expect(!h.tracker.isRunning)
        #expect(h.repository.alarms.isEmpty)
    }

    @Test("Starting another alarm replaces the first")
    func replace() async throws {
        let h = TripHarness()
        let home = makeAlarm(kind: .home, isSaved: true)
        try h.library.save(home)
        try await h.start(home, metersAway: 3_000)
        let instant = makeAlarm()
        try await h.start(instant, metersAway: 3_000)
        #expect(h.trips.trip?.alarm.id == instant.id)
        #expect(h.library.saved.map(\.isOn) == [false])
        #expect(h.ringer.backup != nil)
    }

    @Test("A trip interrupted by a restart carries on")
    func restore() {
        var alarm = makeAlarm()
        alarm.isOn = true
        alarm.backupDate = Track.start + 600
        let h = TripHarness(existing: [alarm])
        h.trips.activate()
        #expect(h.trips.trip?.alarm.id == alarm.id)
        #expect(h.tracker.isRunning)
        #expect(h.ringer.stopCount == 0)
    }

    @Test("A trip whose backup rang while the app was closed is over")
    func restoreAfterBackup() {
        var alarm = makeAlarm(kind: .home, isSaved: true)
        alarm.isOn = true
        alarm.backupDate = Track.start - 60
        let h = TripHarness(existing: [alarm])
        h.trips.activate()
        #expect(h.trips.trip == nil)
        #expect(h.library.saved.map(\.isOn) == [false])
    }

    @Test("Old, repeated and invalid fixes are ignored")
    func badFixes() async throws {
        let h = TripHarness()
        try await h.start(makeAlarm(), metersAway: 3_000)
        h.time += 100
        await h.trips.process(Track.sample(100, at: 10))
        await h.trips.process(Track.sample(100, at: 99, accuracy: -1))
        await h.trips.process(Track.sample(100, at: 99, accuracy: 5_000))
        #expect(h.ringer.rung.isEmpty)
        #expect(h.trips.trip?.isRinging == false)
    }

    @Test("There is only ever one Home")
    func oneHome() throws {
        let h = TripHarness()
        try h.library.save(makeAlarm(kind: .home, isSaved: true))
        let newer = makeAlarm(kind: .home, isSaved: true)
        try h.library.save(newer)
        try h.library.save(makeAlarm(isSaved: true))
        try h.library.save(makeAlarm(isSaved: true))
        #expect(h.library.saved.count == 3)
        #expect(h.library.saved.first?.id == newer.id)
    }
}

@MainActor
@Suite("Storage and navigation")
struct StorageAndNavigationTests {
    @Test("Alarms survive storage unchanged")
    func roundTrip() throws {
        let repository = SwiftDataAlarmRepository(container: try AlarmStore.makeContainer(inMemory: true))
        var alarm = makeAlarm(kind: .office, distance: 1_000, leadTime: 600, isSaved: true)
        try repository.save(alarm)
        #expect(try repository.all() == [alarm])
        alarm.isOn = true
        alarm.backupDate = Track.start
        try repository.save(alarm)
        #expect(try repository.all() == [alarm])
        try repository.delete(id: alarm.id)
        #expect(try repository.all().isEmpty)
    }

    @Test("Widget links open the right screen")
    func links() async throws {
        let coordinator = AppCoordinator()
        coordinator.open(AppLink.newAlarm)
        #expect(coordinator.path == [.search(.instant)])
        coordinator.open(AppLink.trip)
        while coordinator.path.isEmpty { await Task.yield() }
        #expect(coordinator.path == [.trip])
        coordinator.open(try #require(URL(string: "https://example.com/new")))
        #expect(coordinator.path == [.trip])
        coordinator.tripEnded()
        #expect(coordinator.path.isEmpty)
    }

    @Test("Starting an alarm returns home once the sheet has closed")
    func sheetThenHome() {
        let coordinator = AppCoordinator()
        coordinator.pickPlace(for: .instant)
        coordinator.chooseOnMap(for: .instant)
        coordinator.picked(makeAlarm().place, for: .instant)
        coordinator.alarmStarted()
        #expect(coordinator.sheet == nil)
        #expect(coordinator.path.count == 2)
        coordinator.sheetClosed()
        #expect(coordinator.path.isEmpty)
    }
}
