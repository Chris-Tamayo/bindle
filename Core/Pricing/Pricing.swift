import Foundation

/// A card's planning price: TCGplayer USD market price of its main printing
/// (PRD: Prices). Estimates for planning, not offers.
struct CardPrice: Decodable, Equatable, Sendable {
    let key: String
    let variant: String
    let currency: String
    let marketPrice: Decimal
    let updatedAt: Date
}

/// One latest price row for the card detail screen.
struct PriceDetail: Decodable, Equatable, Identifiable, Sendable {
    let source: String
    let variant: String
    let currency: String
    let marketPrice: Decimal
    let lowPrice: Decimal?
    let updatedAt: Date

    var id: String { "\(source)-\(variant)" }

    var sourceLabel: String { source == "tcgplayer" ? "TCGplayer" : "Cardmarket" }

    /// "holofoil" -> "Holofoil", "reverse-holofoil" -> "Reverse holofoil".
    var variantLabel: String {
        let spaced = variant.replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "([a-z])([A-Z0-9])", with: "$1 $2", options: .regularExpression)
            .lowercased()
        return spaced.prefix(1).uppercased() + spaced.dropFirst()
    }
}

struct BuyLink: Decodable, Equatable, Identifiable, Sendable {
    let provider: String
    let label: String
    let url: URL
    let isAffiliate: Bool

    var id: String { provider }
}

enum Money {
    /// "$86" for whole amounts, "$5.40" otherwise. USD only in the MVP.
    static func format(_ amount: Decimal, currency: String = "USD") -> String {
        let style = Decimal.FormatStyle.Currency(code: currency, locale: Locale(identifier: "en_US"))
        let whole = amount.rounded(scale: 0) == amount && amount >= 10
        return amount.formatted(whole ? style.precision(.fractionLength(0)) : style.precision(.fractionLength(2)))
    }
}

extension Decimal {
    func rounded(scale: Int) -> Decimal {
        var value = self
        var result = Decimal()
        NSDecimalRound(&result, &value, scale, .plain)
        return result
    }
}

/// Page money math, straight from the PRD (Calculation rules):
///   ownedValue = sum(price of owned slots with price data)
///   costToComplete = sum(price of wanted slots with price data)
///   pageValue = ownedValue + costToComplete
///   priceCoverage = priced slots / non-empty slots
/// Unpriced cards are excluded, never counted as $0.
struct PageValue: Equatable, Sendable {
    var ownedValue: Decimal = 0
    var costToComplete: Decimal = 0
    var pricedSlots = 0
    var filledSlots = 0
    var pricedWanted = 0
    var wantedSlots = 0

    init(grid: PageGrid, prices: [String: CardPrice]) { self.init(slots: grid.slots, prices: prices) }

    /// A card in several pockets counts once: you only need to own it once.
    init(slots: [Slot], prices: [String: CardPrice]) {
        var counted = Set<String>()
        for slot in slots {
            guard let card = slot.card, counted.insert(card.printingKey).inserted else { continue }
            filledSlots += 1
            if slot.state == .wanted { wantedSlots += 1 }
            guard let price = prices[card.printingKey] else { continue }
            pricedSlots += 1
            switch slot.state {
            case .owned: ownedValue += price.marketPrice
            case .wanted:
                costToComplete += price.marketPrice
                pricedWanted += 1
            case .empty: break
            }
        }
    }

    init(adding values: [PageValue]) {
        for value in values {
            ownedValue += value.ownedValue
            costToComplete += value.costToComplete
            pricedSlots += value.pricedSlots
            filledSlots += value.filledSlots
            pricedWanted += value.pricedWanted
            wantedSlots += value.wantedSlots
        }
    }

    var pageValue: Decimal { ownedValue + costToComplete }
    var coverage: Double { filledSlots == 0 ? 0 : Double(pricedSlots) / Double(filledSlots) }
    var hasPrices: Bool { pricedSlots > 0 }

    /// "$86 to complete", or nil when no wanted card has a price.
    var costLabel: String? {
        guard wantedSlots > 0, pricedWanted > 0 else { return nil }
        return "\(Money.format(costToComplete)) to complete"
    }

    /// "$142 total", or nil when nothing is priced.
    var totalLabel: String? {
        hasPrices ? "\(Money.format(pageValue)) total" : nil
    }

    /// "Based on 5 of 6 missing cards", only when some wanted cards are unpriced.
    var coverageNote: String? {
        guard pricedWanted < wantedSlots, pricedWanted > 0 else { return nil }
        return "Based on \(pricedWanted) of \(wantedSlots) missing cards"
    }
}

/// The server side of prices and Buy Now.
protocol PriceService: Sendable {
    func prices(for cards: [CardRef]) async throws -> [String: CardPrice]
    func detail(for card: CardRef) async throws -> [PriceDetail]
    func buyLinks(for card: CardRef) async throws -> [BuyLink]
    func recordClick(_ link: BuyLink, card: CardRef) async
    /// Stored market prices for the card, every source and printing.
    func history(for card: CardRef) async throws -> [PricePoint]
}

extension PriceService {
    func history(for card: CardRef) async throws -> [PricePoint] { [] }
}

extension CardRef {
    /// How the server finds this card: catalog id, or TCGdex id + language.
    var priceReference: [String: String] {
        var ref = ["key": printingKey, "id": id, "language": language.rawValue]
        if let tcgdexId { ref["tcgdexId"] = tcgdexId }
        // A printing gets its own price only, never a substitute (PRD v1.4 B).
        if let variant { ref["variant"] = variant }
        return ref
    }
}

struct SupabasePriceService: PriceService {
    let http: SupabaseHTTP

    func prices(for cards: [CardRef]) async throws -> [String: CardPrice] {
        var result: [String: CardPrice] = [:]
        let unique = Array(Dictionary(cards.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }).values)
        for start in stride(from: 0, to: unique.count, by: 200) {
            let chunk = unique[start..<min(start + 200, unique.count)]
            let data = try await http.rpc("card_prices", ["refs": chunk.map(\.priceReference)], bearer: nil)
            let rows: [CardPrice] = try decode(data)
            for row in rows { result[row.key] = row }
        }
        return result
    }

    func detail(for card: CardRef) async throws -> [PriceDetail] {
        try decode(try await http.rpc("card_price_detail", ["ref": card.priceReference], bearer: nil))
    }

    func buyLinks(for card: CardRef) async throws -> [BuyLink] {
        try decode(try await http.rpc("buy_links", ["ref": card.priceReference], bearer: nil))
    }

    func recordClick(_ link: BuyLink, card: CardRef) async {
        _ = try? await http.rpc(
            "record_buy_click",
            ["provider_name": link.provider, "ref": card.priceReference, "affiliate": link.isAffiliate],
            bearer: nil
        )
    }

    /// Reads `public.price_history` (public, read-only) for a catalog card.
    /// Bundled fixture cards have no catalog id, so no history.
    func history(for card: CardRef) async throws -> [PricePoint] {
        guard UUID(uuidString: card.id) != nil else { return [] }
        var query = [
            URLQueryItem(name: "select", value: "source,variant,day,market_price"),
            URLQueryItem(name: "card_id", value: "eq.\(card.id)"),
            URLQueryItem(name: "order", value: "day.asc"),
            URLQueryItem(name: "limit", value: "1000")
        ]
        // A printing's history only, never a substitute (PRD v1.4 B).
        if let variant = card.variant { query.append(URLQueryItem(name: "variant", value: "eq.\(variant)")) }
        return try decode(try await http.get("rest/v1/price_history", query: query))
    }

    private func decode<T: Decodable>(_ data: Data) throws -> T {
        do {
            return try SupabaseDate.decoder.decode(T.self, from: data)
        } catch {
            throw SupabaseError.invalidResponse
        }
    }
}

/// No backend: no prices and no links. The app shows "No price data" rather
/// than inventing numbers (PRD: never $0, never invent a listing).
struct NoPriceService: PriceService {
    func prices(for cards: [CardRef]) async throws -> [String: CardPrice] { [:] }
    func detail(for card: CardRef) async throws -> [PriceDetail] { [] }
    func buyLinks(for card: CardRef) async throws -> [BuyLink] { [] }
    func recordClick(_ link: BuyLink, card: CardRef) async {}
}

/// UI tests only (`-slow-prices`): prices stay loading for a minute, so the
/// price skeletons can be seen and tested.
struct SlowPriceService: PriceService {
    func prices(for cards: [CardRef]) async throws -> [String: CardPrice] {
        try await Task.sleep(for: .seconds(60))
        return [:]
    }
    func detail(for card: CardRef) async throws -> [PriceDetail] { [] }
    func buyLinks(for card: CardRef) async throws -> [BuyLink] { [] }
    func recordClick(_ link: BuyLink, card: CardRef) async {}
}

/// UI tests only (`-fixture-prices`): one TCGplayer price for every card, with
/// months of history and the last week daily, so card detail's sparkline can be seen.
struct FixturePriceService: PriceService {
    static let history: [(day: String, price: Decimal)] = [
        ("2026-07-31", 62), ("2026-08-31", 64.5), ("2026-09-30", 61), ("2026-10-31", 70),
        ("2026-11-30", 78), ("2026-12-08", 80), ("2026-12-10", 83.25), ("2026-12-12", 86)
    ]

    func prices(for cards: [CardRef]) async throws -> [String: CardPrice] {
        Dictionary(cards.map { card in
            (card.printingKey, CardPrice(key: card.printingKey, variant: "holofoil", currency: "USD", marketPrice: 86, updatedAt: .now))
        }, uniquingKeysWith: { first, _ in first })
    }

    func detail(for card: CardRef) async throws -> [PriceDetail] {
        [PriceDetail(source: "tcgplayer", variant: "holofoil", currency: "USD", marketPrice: 86, lowPrice: nil,
                     updatedAt: PricePoint.dayFormat.date(from: "2026-12-12") ?? .now)]
    }

    func history(for card: CardRef) async throws -> [PricePoint] {
        Self.history.compactMap { entry in
            PricePoint.dayFormat.date(from: entry.day).map {
                PricePoint(source: "tcgplayer", variant: "holofoil", day: $0, marketPrice: entry.price)
            }
        }
    }

    func buyLinks(for card: CardRef) async throws -> [BuyLink] { [] }
    func recordClick(_ link: BuyLink, card: CardRef) async {}
}
