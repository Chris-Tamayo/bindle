import Foundation
import Observation

/// In-memory price cache shared by every screen. Views ask for the cards
/// they show; each card is fetched at most once per launch.
@MainActor
@Observable
final class PriceStore {
    private(set) var prices: [String: CardPrice] = [:]
    private var requested: Set<String> = []
    private let service: any PriceService

    init(service: any PriceService) {
        self.service = service
    }

    var buyService: any PriceService { service }

    /// Loads prices for any of these cards not asked for yet. Failures are
    /// quiet: the card just shows "No price data" until the next launch.
    func load(_ cards: [CardRef]) async {
        let missing = cards.filter { !requested.contains($0.printingKey) }
        guard !missing.isEmpty else { return }
        for card in missing { requested.insert(card.printingKey) }
        do {
            let found = try await service.prices(for: missing)
            prices.merge(found) { _, new in new }
        } catch {
            for card in missing { requested.remove(card.printingKey) }
        }
    }

    func price(for card: CardRef) -> CardPrice? { prices[card.printingKey] }

    func value(of grid: PageGrid) -> PageValue { PageValue(grid: grid, prices: prices) }
}
