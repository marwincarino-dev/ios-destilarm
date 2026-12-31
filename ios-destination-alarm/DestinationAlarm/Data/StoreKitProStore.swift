import Foundation
import StoreKit

/// The one-time Pro purchase. Apple verifies it on the device, so there is no server.
@MainActor
final class StoreKitProStore: ProPurchasing {
    static let productID = "mpsc.tripalarm.pro"

    let changes: AsyncStream<Void>

    private var product: Product?
    private let listener: Task<Void, Never>

    init() {
        let (changes, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        self.changes = changes
        listener = Task {
            for await update in Transaction.updates {
                guard case .verified(let transaction) = update,
                      transaction.productID == Self.productID else { continue }
                await transaction.finish()
                continuation.yield()
            }
        }
    }

    deinit { listener.cancel() }

    func isOwned() async -> Bool {
        for await entitlement in Transaction.currentEntitlements {
            if case .verified(let transaction) = entitlement,
               transaction.productID == Self.productID, transaction.revocationDate == nil {
                return true
            }
        }
        return false
    }

    func price() async -> String? {
        if let loaded = try? await Product.products(for: [Self.productID]).first { product = loaded }
        return product?.displayPrice
    }

    func purchase() async throws -> PurchaseOutcome {
        if product == nil { _ = await price() }
        guard let product else { throw StoreKitError.notAvailableInStorefront }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                return .purchased
            case .success(.unverified(_, let error)):
                throw error
            case .pending:
                return .pending
            case .userCancelled:
                return .cancelled
            @unknown default:
                return .cancelled
            }
        } catch StoreKitError.userCancelled {
            return .cancelled
        }
    }

    func restore() async throws -> Bool {
        if await isOwned() { return true }
        do {
            try await AppStore.sync()
        } catch StoreKitError.userCancelled {
            // Falls through to the answer the device already has.
        }
        return await isOwned()
    }
}

#if DEBUG
/// Stands in for the App Store in interface tests.
@MainActor
final class DebugProStore: ProPurchasing {
    let changes = AsyncStream<Void> { _ in }
    private var owned: Bool

    init(owned: Bool) { self.owned = owned }

    func isOwned() async -> Bool { owned }
    func price() async -> String? { "$3.99" }
    func purchase() async throws -> PurchaseOutcome {
        owned = true
        return .purchased
    }
    func restore() async throws -> Bool { owned }
}
#endif
