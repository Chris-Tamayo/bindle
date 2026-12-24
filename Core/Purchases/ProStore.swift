import Foundation
import Observation
import StoreKit

/// How MyBinder Pro is billed: $4.99 a month or $29.99 a year, no trial at launch
/// (PRD: Monetization, Q13/Q21; yearly added by the owner, 2026-12-24).
enum ProPlan: String, CaseIterable, Sendable {
    case monthly, yearly

    /// Must match App Store Connect exactly.
    var productID: String { "com.tamagostudio.bindle.pro.\(rawValue)" }

    var title: String {
        switch self {
        case .monthly: "Monthly"
        case .yearly: "Yearly"
        }
    }

    /// "$4.99/month"
    var unit: String {
        switch self {
        case .monthly: "month"
        case .yearly: "year"
        }
    }
}

struct ProProduct: Equatable, Sendable {
    let plan: ProPlan
    /// Localized price from the App Store, e.g. "$4.99".
    let displayPrice: String
    /// What a yearly plan comes to each month, e.g. "$2.50". Nil for monthly.
    var perMonth: String?

    /// "$4.99/month"
    var priceLabel: String { "\(displayPrice)/\(plan.unit)" }
}

/// StoreKit behind a protocol so the rules are testable and UI tests can
/// run without the App Store.
protocol PurchaseBackend: Sendable {
    /// The plans on sale, in `ProPlan` order. Empty when the App Store has none.
    func loadProducts() async throws -> [ProProduct]
    /// Buys Pro. Returns true when the subscription is active afterwards,
    /// false when the user cancelled or it is pending (Ask to Buy).
    func purchase(_ plan: ProPlan) async throws -> Bool
    /// Syncs with the App Store (Restore purchases).
    func restore() async throws
    func isEntitled() async -> Bool
    /// Fires whenever a transaction changes (renewal, refund, lapse, Family).
    func transactionUpdates() -> AsyncStream<Void>
}

/// Free tier: 20 pages in total, across as many binders as you like, plus one
/// master set binder of any size, forever. Pro: unlimited (PRD: Free tier).
enum BinderLimits {
    static let freePages = 20
    static let freeMasterSets = 1

    /// Whether `adding` more pages fit when the user already has `existing`.
    /// Someone over the limit (Pro lapsed) keeps every page but can't add more.
    static func canAddPages(_ adding: Int = 1, existing: Int, isPro: Bool) -> Bool {
        isPro || existing + adding <= freePages
    }

    static func canStartMasterSet(existing: Int, isPro: Bool) -> Bool {
        isPro || existing < freeMasterSets
    }

    /// "12 of 20 free pages used"
    static func usageLabel(_ count: Int) -> String {
        "\(min(count, freePages)) of \(freePages) free pages used"
    }
}

@MainActor
@Observable
final class ProStore {
    private(set) var isSubscribed = false
    /// Free Pro given on the server, for good or until a date.
    var grant: ProGrant?
    private(set) var products: [ProProduct] = []
    private(set) var isLoadingProducts = false
    private(set) var isWorking = false
    var errorText: String?

    private let backend: any PurchaseBackend
    private var updatesTask: Task<Void, Never>?

    init(backend: any PurchaseBackend) {
        self.backend = backend
    }

    var isPro: Bool { isSubscribed || grant?.isActive() == true }

    /// Loads the plans and current entitlement, then follows changes.
    func start() async {
        await refresh()
        await loadProducts()
        guard updatesTask == nil else { return }
        let updates = backend.transactionUpdates()
        updatesTask = Task { [weak self] in
            for await _ in updates { await self?.refresh() }
        }
    }

    /// Asks the App Store for the plans, unless they're already here.
    func loadProducts() async {
        guard products.isEmpty, !isLoadingProducts else { return }
        isLoadingProducts = true
        defer { isLoadingProducts = false }
        products = (try? await backend.loadProducts()) ?? []
    }

    func refresh() async {
        isSubscribed = await backend.isEntitled()
    }

    /// Returns true when Pro is active afterwards.
    @discardableResult
    func purchase(_ plan: ProPlan) async -> Bool {
        isWorking = true
        defer { isWorking = false }
        do {
            let active = try await backend.purchase(plan)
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
    func loadProducts() async throws -> [ProProduct] {
        let found = try await Product.products(for: ProPlan.allCases.map(\.productID))
        return ProPlan.allCases.compactMap { plan in
            guard let product = found.first(where: { $0.id == plan.productID }) else { return nil }
            let perMonth = plan == .yearly ? (product.price / 12).formatted(product.priceFormatStyle) : nil
            return ProProduct(plan: plan, displayPrice: product.displayPrice, perMonth: perMonth)
        }
    }

    func purchase(_ plan: ProPlan) async throws -> Bool {
        guard let product = try await Product.products(for: [plan.productID]).first else { return false }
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
        let productIDs = Set(ProPlan.allCases.map(\.productID))
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            if productIDs.contains(transaction.productID), transaction.revocationDate == nil,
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

    /// The last plan bought, for tests.
    private(set) var purchased: ProPlan?

    func loadProducts() async throws -> [ProProduct] {
        [
            ProProduct(plan: .monthly, displayPrice: "$4.99"),
            ProProduct(plan: .yearly, displayPrice: "$29.99", perMonth: "$2.50"),
        ]
    }

    func purchase(_ plan: ProPlan) async throws -> Bool {
        purchased = plan
        subscribed = true
        return true
    }
    func restore() async throws {}
    func isEntitled() async -> Bool { subscribed }
    nonisolated func transactionUpdates() -> AsyncStream<Void> { AsyncStream { $0.finish() } }

    func lapse() { subscribed = false }
}
