import Foundation
import Observation
import StoreKit

/// MyBinder Pro: $4.99/month, no trial at launch (PRD: Monetization, Q13/Q21).
enum ProProductID {
    static let monthly = "com.tamagostudio.bindle.pro.monthly"
}

struct ProProduct: Equatable, Sendable {
    let id: String
    /// Localized price from the App Store, e.g. "$4.99".
    let displayPrice: String
}

/// StoreKit behind a protocol so the rules are testable and UI tests can
/// run without the App Store.
protocol PurchaseBackend: Sendable {
    func loadProduct() async throws -> ProProduct?
    /// Buys Pro. Returns true when the subscription is active afterwards,
    /// false when the user cancelled or it is pending (Ask to Buy).
    func purchase() async throws -> Bool
    /// Syncs with the App Store (Restore purchases).
    func restore() async throws
    func isEntitled() async -> Bool
    /// Fires whenever a transaction changes (renewal, refund, lapse, Family).
    func transactionUpdates() -> AsyncStream<Void>
}

/// Free tier: 3 binders of up to 40 pages each, forever. Pro: unlimited
/// (PRD: Free tier). 40 pages is about what a real 9-pocket binder holds.
enum BinderLimits {
    static let freeBinders = 3
    static let freePagesPerBinder = 40

    /// Whether `adding` more pages fit in a binder that has `existing` pages.
    /// A binder already over the limit (Pro lapsed) keeps its pages but can't grow.
    static func canAddPages(_ adding: Int = 1, existing: Int, isPro: Bool) -> Bool {
        isPro || existing + adding <= freePagesPerBinder
    }

    /// "12 of 40 pages"
    static func pageUsageLabel(_ count: Int) -> String {
        "\(min(count, freePagesPerBinder)) of \(freePagesPerBinder) pages"
    }

    static func canCreateBinder(existing: Int, isPro: Bool) -> Bool {
        isPro || existing < freeBinders
    }

    /// When Pro lapses, the 3 oldest binders stay editable and the rest
    /// become read-only. Nothing is deleted (PRD: Paywall rules).
    static func readOnlyBinderIDs(_ binders: [(id: UUID, createdAt: Date)], isPro: Bool) -> Set<UUID> {
        guard !isPro else { return [] }
        let ordered = binders.sorted { ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString) }
        return Set(ordered.dropFirst(freeBinders).map(\.id))
    }

    /// "2 of 3 free binders used"
    static func usageLabel(_ count: Int) -> String {
        "\(min(count, freeBinders)) of \(freeBinders) free binders used"
    }
}

@MainActor
@Observable
final class ProStore {
    private(set) var isSubscribed = false
    /// Pro granted on the server, e.g. a leaderboard month (PRD Q23).
    var grantedByServer = false
    private(set) var product: ProProduct?
    private(set) var isWorking = false
    var errorText: String?

    private let backend: any PurchaseBackend
    private var updatesTask: Task<Void, Never>?

    init(backend: any PurchaseBackend) {
        self.backend = backend
    }

    var isPro: Bool { isSubscribed || grantedByServer }

    /// Loads the product and current entitlement, then follows changes.
    func start() async {
        await refresh()
        if product == nil { product = try? await backend.loadProduct() }
        guard updatesTask == nil else { return }
        let updates = backend.transactionUpdates()
        updatesTask = Task { [weak self] in
            for await _ in updates { await self?.refresh() }
        }
    }

    func refresh() async {
        isSubscribed = await backend.isEntitled()
    }

    /// Returns true when Pro is active afterwards.
    @discardableResult
    func purchase() async -> Bool {
        isWorking = true
        defer { isWorking = false }
        do {
            let active = try await backend.purchase()
            await refresh()
            errorText = nil
            return active && isPro
        } catch {
            errorText = "The purchase didn't go through. You weren't charged. Try again in a moment."
            return false
        }
    }

    func restore() async {
        isWorking = true
        defer { isWorking = false }
        do {
            try await backend.restore()
            await refresh()
            errorText = isSubscribed ? nil : "No active \(AppBrand.pro) subscription was found for this Apple ID."
        } catch {
            errorText = "Couldn't reach the App Store. Try again in a moment."
        }
    }
}

/// The real App Store.
struct StoreKitBackend: PurchaseBackend {
    func loadProduct() async throws -> ProProduct? {
        guard let product = try await Product.products(for: [ProProductID.monthly]).first else { return nil }
        return ProProduct(id: product.id, displayPrice: product.displayPrice)
    }

    func purchase() async throws -> Bool {
        guard let product = try await Product.products(for: [ProProductID.monthly]).first else { return false }
        switch try await product.purchase() {
        case .success(let verification):
            guard case .verified(let transaction) = verification else { return false }
            await transaction.finish()
            return true
        case .pending, .userCancelled:
            return false
        @unknown default:
            return false
        }
    }

    func restore() async throws {
        try await AppStore.sync()
    }

    func isEntitled() async -> Bool {
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            if transaction.productID == ProProductID.monthly, transaction.revocationDate == nil,
               (transaction.expirationDate ?? .distantFuture) > .now {
                return true
            }
        }
        return false
    }

    func transactionUpdates() -> AsyncStream<Void> {
        AsyncStream { continuation in
            let task = Task {
                for await result in Transaction.updates {
                    if case .verified(let transaction) = result { await transaction.finish() }
                    continuation.yield()
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// In-memory stand-in for UI tests (`-ui-testing`, plus `-pro` to start subscribed).
actor FakePurchaseBackend: PurchaseBackend {
    private var subscribed: Bool

    init(subscribed: Bool = false) {
        self.subscribed = subscribed
    }

    func loadProduct() async throws -> ProProduct? { ProProduct(id: ProProductID.monthly, displayPrice: "$4.99") }
    func purchase() async throws -> Bool {
        subscribed = true
        return true
    }
    func restore() async throws {}
    func isEntitled() async -> Bool { subscribed }
    nonisolated func transactionUpdates() -> AsyncStream<Void> { AsyncStream { $0.finish() } }

    func lapse() { subscribed = false }
}
