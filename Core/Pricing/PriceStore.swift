import Foundation
import Observation

/// In-memory price cache shared by every screen. Views ask for the cards
/// they show; each card is fetched at most once per launch.
@MainActor
@Observable
final class PriceStore {
    private(set) var prices: [String: CardPrice] = [:]
    private var requested: Set<String> = []
    /// Cards whose fetch has finished, with or without a price. Anything not
    /// here and not priced is still loading, so it shows a skeleton.
    private var resolved: Set<String> = []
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
        for card in missing {
            requested.insert(card.printingKey)
            resolved.remove(card.printingKey)
        }
        // The fetch runs on its own task: when the screen that asked goes
        // away (switching tabs cancels its .task), the fetch still finishes,
        // so the card isn't shown as "No price data" while its price is
        // still on the way.
        let service = service
        let fetch = Task { try await service.prices(for: missing) }
        do {
            let found = try await fetch.value
            prices.merge(found) { _, new in new }
        } catch {
            for card in missing { requested.remove(card.printingKey) }
        }
        for card in missing { resolved.insert(card.printingKey) }
    }

    /// True until this card's price has loaded or its fetch has finished empty.
    func isLoading(_ card: CardRef) -> Bool {
        prices[card.printingKey] == nil && !resolved.contains(card.printingKey)
    }

    func price(for card: CardRef) -> CardPrice? { prices[card.printingKey] }

    func value(of grid: PageGrid) -> PageValue { PageValue(grid: grid, prices: prices) }
}
