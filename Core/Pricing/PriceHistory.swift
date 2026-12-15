import Foundation

/// One stored market price: a card's price at one source and printing on one
/// day (`public.price_history`). The backend writes a day only when the price
/// moved, keeps every day for the last week, and the last day of each month
/// before that (PRD v1.1: price-history sparkline).
struct PricePoint: Decodable, Equatable, Sendable {
    let source: String
    let variant: String
    let day: Date
    let marketPrice: Decimal

    /// Matches `PriceDetail.id`, so each price row finds its own history.
    var seriesID: String { "\(source)-\(variant)" }

    enum CodingKeys: String, CodingKey {
        case source, variant, day
        case marketPrice = "market_price"
    }

    init(source: String, variant: String, day: Date, marketPrice: Decimal) {
        self.source = source
        self.variant = variant
        self.day = day
        self.marketPrice = marketPrice
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        source = try container.decode(String.self, forKey: .source)
        variant = try container.decode(String.self, forKey: .variant)
        let dayText = try container.decode(String.self, forKey: .day)
        guard let day = Self.dayFormat.date(from: dayText) else {
            throw DecodingError.dataCorruptedError(forKey: .day, in: container, debugDescription: "Bad day \(dayText)")
        }
        self.day = day
        marketPrice = try container.decode(Decimal.self, forKey: .marketPrice)
    }

    /// Postgres `date`: "2026-12-14", read as midnight UTC.
    static let dayFormat: DateFormatter = {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(identifier: "UTC")
        format.dateFormat = "yyyy-MM-dd"
        return format
    }()
}

/// A price row's history, ready for a sparkline: oldest first, with how much
/// it moved and an honest note on how often it was sampled.
struct PriceTrend: Equatable, Sendable {
    let points: [PricePoint]

    /// The history of one price row, or nil with fewer than two days to draw.
    init?(_ points: [PricePoint], seriesID: String) {
        let series = points.filter { $0.seriesID == seriesID }.sorted { $0.day < $1.day }
        guard series.count >= 2 else { return nil }
        self.points = series
    }

    var first: PricePoint { points[0] }
    var last: PricePoint { points[points.count - 1] }

    /// Whole-percent change from the first point to the last.
    var percentChange: Int {
        guard first.marketPrice > 0 else { return 0 }
        let change = (last.marketPrice - first.marketPrice) / first.marketPrice * 100
        return NSDecimalNumber(decimal: change.rounded(scale: 0)).intValue
    }

    /// "Up 12% since Mar 2026", "Down 4% since …", "No change since …".
    var summary: String {
        let since = "since \(Self.monthYear(first.day))"
        switch percentChange {
        case let change where change > 0: return "Up \(change)% \(since)"
        case let change where change < 0: return "Down \(-change)% \(since)"
        default: return "No change \(since)"
        }
    }

    /// For VoiceOver: the summary with both prices.
    var spokenSummary: String {
        "\(summary), from \(Money.format(first.marketPrice)) to \(Money.format(last.marketPrice))"
    }

    /// How the backend keeps history, so the line isn't read as daily throughout.
    static let samplingNote = "Daily for the last 7 days, monthly before that."

    /// Values for drawing, as Doubles.
    var values: [Double] { points.map { NSDecimalNumber(decimal: $0.marketPrice).doubleValue } }

    private static func monthYear(_ date: Date) -> String {
        var style = Date.FormatStyle.dateTime.month(.abbreviated).year()
        style.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return date.formatted(style)
    }
}
