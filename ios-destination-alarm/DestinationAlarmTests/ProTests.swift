import Foundation
import StoreKitTest
import Testing
@testable import DestinationAlarm

@MainActor
final class StubProStore: ProPurchasing {
    struct Failure: Error {}
    let changes: AsyncStream<Void>
    private let continuation: AsyncStream<Void>.Continuation
    var owned = false
    var outcome = PurchaseOutcome.purchased
    var fails = false
    var displayPrice: String? = "$3.99"

    init() { (changes, continuation) = AsyncStream.makeStream() }

    func announce(owned: Bool) {
        self.owned = owned
        continuation.yield()
    }
    func isOwned() async -> Bool { owned }
    func price() async -> String? { displayPrice }
    func purchase() async throws -> PurchaseOutcome {
        if fails { throw Failure() }
        if outcome == .purchased { owned = true }
        return outcome
    }
    func restore() async throws -> Bool {
        if fails { throw Failure() }
        return owned
    }
}

@MainActor
struct ProHarness {
    let store = StubProStore()
    let defaults: UserDefaults
    let access: ProAccess

    init(remembered: Bool = false) {
        defaults = UserDefaults(suiteName: "pro-tests-\(UUID().uuidString)")!
        defaults.set(remembered, forKey: AppGroup.proKey)
        access = ProAccess(store: store, defaults: defaults)
    }

    var widgetsUnlocked: Bool { defaults.bool(forKey: AppGroup.proKey) }

    func alarmSheet(_ draft: AlarmDraft, saved: [PlaceAlarm] = []) -> (SetAlarmViewModel, TripHarness) {
        let trip = TripHarness(existing: saved)
        let model = SetAlarmViewModel(
            draft: draft, library: trip.library, trips: trip.trips,
            preferences: AppPreferences(defaults: defaults), pro: access, onStarted: {}, onSaved: {}
        )
        return (model, trip)
    }
}

@MainActor
@Suite("Pro")
struct ProTests {
    @Test("Home and Office are free, other places need Pro")
    func savingRule() async throws {
        let h = ProHarness()
        #expect(h.access.canSave(.home) && h.access.canSave(.office))
        #expect(!h.access.canSave(.custom))
        #expect(h.access.canSave(.custom, editing: makeAlarm(isSaved: true)))
        #expect(!h.access.canSave(.custom, editing: makeAlarm(kind: .home, isSaved: true)))
        #expect(try await h.access.purchase() == .purchased)
        #expect(h.access.canSave(.custom))
        #expect(h.widgetsUnlocked)
    }

    @Test("Waiting, cancelling and failing unlock nothing")
    func notBought() async {
        let h = ProHarness()
        let model = ProViewModel(access: h.access)
        await model.loadPrice()
        #expect(model.price == .ready("$3.99"))
        h.store.outcome = .pending
        await model.buy()
        #expect(model.notice == .pending)
        h.store.outcome = .cancelled
        await model.buy()
        #expect(model.notice == nil)
        h.store.fails = true
        await model.buy()
        #expect(model.notice == .failed)
        #expect(!h.access.isPro && !h.widgetsUnlocked && !model.isWorking)
    }

    @Test("Restoring reports whether anything was found")
    func restore() async {
        let h = ProHarness()
        let model = ProViewModel(access: h.access)
        await model.restore()
        #expect(model.notice == .nothingToRestore)
        h.store.owned = true
        await model.restore()
        #expect(model.notice == nil && h.access.isPro)
    }

    @Test("An unreachable App Store is shown as such")
    func offline() async {
        let h = ProHarness()
        h.store.displayPrice = nil
        let model = ProViewModel(access: h.access)
        await model.loadPrice()
        #expect(model.price == .unavailable)
    }

    @Test("Approvals and refunds arrive by themselves")
    func changes() async {
        let h = ProHarness()
        h.access.activate()
        h.store.announce(owned: true)
        while !h.access.isPro { await Task.yield() }
        #expect(h.widgetsUnlocked)
        h.store.announce(owned: false)
        while h.access.isPro { await Task.yield() }
        #expect(!h.widgetsUnlocked)
    }

    @Test("After a refund, a saved place still starts and rings")
    func refundKeepsPlaces() async throws {
        let h = ProHarness(remembered: true)
        let trip = TripHarness()
        let place = makeAlarm(isSaved: true)
        try trip.library.save(place)
        await h.access.refresh()
        #expect(!h.access.isPro)
        trip.tracker.current = Track.sample(3_000, at: 0)
        await trip.trips.startSavedAlarm(id: place.id)
        #expect(trip.trips.trip?.alarm.id == place.id)
        await trip.move(to: 400, after: 60)
        #expect(trip.ringer.rung == [place.id])
        #expect(trip.library.saved.map(\.id) == [place.id])
    }

    @Test("Without Pro, saving takes the unused place and never replaces one by itself")
    func alarmSheet() {
        let h = ProHarness()
        let draft = AlarmDraft.new(makeAlarm().place, .instant)
        let home = makeAlarm(kind: .home, isSaved: true), office = makeAlarm(kind: .office, isSaved: true)

        let (first, _) = h.alarmSheet(draft, saved: [home])
        first.setSaving(true)
        #expect(first.isSaving && first.kind == .office && !first.isOfferingPro)
        first.setKind(.custom)
        #expect(first.isOfferingPro && first.kind == .office)

        let (full, _) = h.alarmSheet(draft, saved: [home, office])
        full.setSaving(true)
        #expect(full.isOfferingPro && !full.isSaving && full.canConfirm)
        full.proUnlocked()
        #expect(full.isSaving && full.kind == .custom)
    }

    @Test("The Pro link waits for an open sheet to close")
    func link() {
        let coordinator = AppCoordinator()
        coordinator.open(AppLink.pro)
        #expect(coordinator.sheet == .pro)
        coordinator.sheet = .setAlarm(.edit(makeAlarm()))
        coordinator.open(AppLink.pro)
        #expect(coordinator.sheet == nil)
        coordinator.sheetClosed()
        #expect(coordinator.sheet == .pro)
    }
}

/// `SKTestSession` cannot load its products on iOS 26.3 and later 26 releases (Apple FB22237318).
private nonisolated var canTestStoreKit: Bool {
    let version = ProcessInfo.processInfo.operatingSystemVersion
    return version.majorVersion != 26 || version.minorVersion < 3
}

/// Runs the real store code against Xcode's local App Store.
@MainActor
@Suite("Pro with StoreKit", .serialized, .enabled(if: canTestStoreKit, "Broken in this iOS version by Apple"))
struct StoreKitProTests {
    private let session: SKTestSession

    init() throws {
        session = try SKTestSession(configurationFileNamed: "TripAlarm")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
    }

    @Test("Buy, then refund")
    func buyAndRefund() async throws {
        let store = StoreKitProStore()
        #expect(await store.price() == "$3.99")
        #expect(await !store.isOwned())
        #expect(try await store.purchase() == .purchased)
        #expect(await store.isOwned())
        #expect(await StoreKitProStore().isOwned(), "A new launch must still find it")

        let transaction = try #require(session.allTransactions().first)
        try session.refundTransaction(identifier: transaction.identifier)
        for _ in 0..<50 where await store.isOwned() { try await Task.sleep(for: .milliseconds(100)) }
        #expect(await !store.isOwned())
    }

    @Test("A purchase waiting for approval unlocks once approved")
    func askToBuy() async throws {
        session.askToBuyEnabled = true
        let store = StoreKitProStore()
        let access = ProAccess(store: store, defaults: UserDefaults(suiteName: "pro-ask-\(UUID().uuidString)")!)
        access.activate()
        #expect(try await access.purchase() == .pending)
        #expect(!access.isPro)
        let waiting = try #require(session.allTransactions().first)
        try session.approveAskToBuyTransaction(identifier: waiting.identifier)
        for _ in 0..<50 where !access.isPro { try await Task.sleep(for: .milliseconds(100)) }
        #expect(access.isPro)
    }
}
