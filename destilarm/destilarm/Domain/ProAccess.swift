import Foundation
import Observation

nonisolated enum PurchaseOutcome: Equatable, Sendable {
    case purchased
    /// Waiting for someone else, such as a parent, to approve it.
    case pending
    case cancelled
}

@MainActor
protocol ProPurchasing: AnyObject {
    /// Fires when ownership may have changed outside a purchase made here:
    /// a refund, an approval, or a purchase on another device.
    var changes: AsyncStream<Void> { get }
    func isOwned() async -> Bool
    /// The price in the user's own currency, or `nil` if the App Store cannot be reached.
    func price() async -> String?
    func purchase() async throws -> PurchaseOutcome
    /// Asks the App Store again, and returns whether Pro is owned.
    func restore() async throws -> Bool
}

/// Whether the user has TripAlarm Pro.
///
/// This only decides what can be added and what the widgets show. It must never be checked
/// when an alarm starts, rings or stops.
@MainActor
@Observable
final class ProAccess {
    /// Starts from the last known answer, so nothing flickers at launch or needs a connection.
    private(set) var isPro: Bool

    @ObservationIgnored private let store: any ProPurchasing
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let onChange: () -> Void
    @ObservationIgnored private var listener: Task<Void, Never>?

    init(
        store: any ProPurchasing,
        defaults: UserDefaults = AppGroup.defaults,
        onChange: @escaping () -> Void = {}
    ) {
        self.store = store
        self.defaults = defaults
        self.onChange = onChange
        isPro = defaults.bool(forKey: AppGroup.proKey)
    }

    func activate() {
        guard listener == nil else { return }
        listener = Task { [weak self, changes = store.changes] in
            await self?.refresh()
            for await _ in changes { await self?.refresh() }
        }
    }

    func refresh() async {
        update(await store.isOwned())
    }

    func price() async -> String? {
        await store.price()
    }

    func purchase() async throws -> PurchaseOutcome {
        let outcome = try await store.purchase()
        if outcome == .purchased { update(true) }
        return outcome
    }

    func restore() async throws -> Bool {
        let isOwned = try await store.restore()
        update(isOwned)
        return isOwned
    }

    /// Home and Office are free. Other places need Pro, except those already saved,
    /// which stay editable after a refund.
    func canSave(_ kind: PlaceKind, editing existing: PlaceAlarm? = nil) -> Bool {
        isPro || kind != .custom || (existing?.isSaved == true && existing?.kind == .custom)
    }

    private func update(_ isOwned: Bool) {
        guard isOwned != isPro else { return }
        isPro = isOwned
        defaults.set(isOwned, forKey: AppGroup.proKey)
        onChange()
    }
}
