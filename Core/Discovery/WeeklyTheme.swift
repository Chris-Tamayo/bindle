import Foundation

/// A weekly theme (PRD v1.1): a prompt for fresh pages, for one week. A page
/// is in it when it carries the theme's tag and was published that week
/// (migration 20261226000000_weekly_themes).
struct WeeklyTheme: Codable, Identifiable, Hashable, Sendable {
    let id: UUID
    let tag: String
    let title: String
    let prompt: String
    let startsAt: Date
    let endsAt: Date
    let pageCount: Int
    let isCurrent: Bool

    enum CodingKeys: String, CodingKey {
        case id, tag, title, prompt
        case startsAt = "starts_at"
        case endsAt = "ends_at"
        case pageCount = "page_count"
        case isCurrent = "is_current"
    }

    /// "Dec 14 – Dec 20": the window's days, the last one inclusive. Themes
    /// run Monday to Monday UTC, so the days are UTC days wherever you are.
    func dateRange(calendar: Calendar = Self.utc) -> String {
        let style = Date.FormatStyle(timeZone: calendar.timeZone).month(.abbreviated).day()
        let lastDay = endsAt.addingTimeInterval(-1)
        return "\(startsAt.formatted(style)) – \(lastDay.formatted(style))"
    }

    static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    /// "3 pages", "1 page", "No pages yet".
    var pageCountLabel: String {
        switch pageCount {
        case 0: "No pages yet"
        case 1: "1 page"
        default: "\(pageCount) pages"
        }
    }

    /// "#eeveelutions-week" as pages show their tags.
    var hashtag: String { "#\(tag)" }

    /// The page tags with this theme's added once, for a page joining it.
    func tags(adding existing: [String]) -> [String] {
        existing.contains(tag) ? existing : existing + [tag]
    }
}

/// Order of a theme's pages.
enum ThemeSort: String, CaseIterable, Sendable {
    case saves
    case newest

    var title: String { self == .saves ? "Most saved" : "Newest" }
}

/// Themes from the server. Builds whose backend doesn't have themes yet get
/// an error here, and the app shows no theme (graceful, not broken).
protocol ThemeService: Sendable {
    /// The running theme first, if any, then earlier ones, newest first.
    func themes(limit: Int) async throws -> [WeeklyTheme]
    func pages(in theme: WeeklyTheme, sort: ThemeSort) async throws -> [PublicPage]
}

extension ThemeService {
    /// The running theme, or nil when none runs or themes aren't available.
    func currentTheme() async -> WeeklyTheme? {
        (try? await themes(limit: 1))?.first { $0.isCurrent }
    }
}

struct SupabaseThemeService: ThemeService {
    let http: SupabaseHTTP
    var accessToken: @Sendable () async -> String?

    func themes(limit: Int) async throws -> [WeeklyTheme] {
        let data = try await http.rpc("recent_themes", ["page_size": limit], bearer: await accessToken())
        do {
            return try SupabaseDate.decoder.decode([WeeklyTheme].self, from: data)
        } catch {
            throw SupabaseError.invalidResponse
        }
    }

    func pages(in theme: WeeklyTheme, sort: ThemeSort) async throws -> [PublicPage] {
        let params: [String: Any] = ["theme": theme.id.uuidString, "sort": sort.rawValue, "page_size": 50]
        let data = try await http.rpc("theme_pages", params, bearer: await accessToken())
        do {
            return try SupabaseDate.decoder.decode([PublicPage].self, from: data)
        } catch {
            throw SupabaseError.invalidResponse
        }
    }
}

/// Sample themes over the fixture pages, for builds without a backend and UI
/// tests: this week's "Eeveelutions week" and last week's "Kanto starters".
struct FixtureThemeService: ThemeService {
    let themes: [WeeklyTheme]
    let discovery: FixtureDiscoveryService

    init(now: Date = .now, discovery: FixtureDiscoveryService = FixtureDiscoveryService()) {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let week = calendar.dateInterval(of: .weekOfYear, for: now)!
        let lastWeek = week.start.addingTimeInterval(-week.duration)
        let samples = [
            ("eevee", "Eeveelutions week", "Eevee and its evolutions, any era, one page.", week.start),
            ("starters", "Kanto starters", "Bulbasaur, Charmander, Squirtle and their evolutions.", lastWeek),
        ]
        themes = samples.enumerated().map { index, sample in
            WeeklyTheme(
                id: UUID(uuidString: String(format: "00000000-0000-0000-0000-0000000e%04d", index + 1))!,
                tag: sample.0, title: sample.1, prompt: sample.2, startsAt: sample.3,
                endsAt: sample.3.addingTimeInterval(week.duration),
                pageCount: discovery.pages.filter { $0.tags.contains(sample.0) }.count, isCurrent: index == 0
            )
        }
        self.discovery = discovery
    }

    func themes(limit: Int) async throws -> [WeeklyTheme] { Array(themes.prefix(limit)) }

    func pages(in theme: WeeklyTheme, sort: ThemeSort) async throws -> [PublicPage] {
        let pages = discovery.pages.filter { $0.tags.contains(theme.tag) }
        return sort == .newest ? pages.sorted { ($0.publishedAt ?? .distantPast) > ($1.publishedAt ?? .distantPast) } : pages
    }
}

/// No themes: the backend isn't configured.
struct NoThemeService: ThemeService {
    func themes(limit: Int) async throws -> [WeeklyTheme] { [] }
    func pages(in theme: WeeklyTheme, sort: ThemeSort) async throws -> [PublicPage] { [] }
}
