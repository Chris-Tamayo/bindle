import Foundation
import SwiftData
import SwiftUI

/// What a share link points at.
enum ShareKind: String, Codable, Sendable {
    case binder, page

    var noun: String { rawValue }
}

/// A binder or page someone shared by link, as anyone holding the link sees it.
struct SharedItem: Decodable, Equatable, Sendable {
    struct SharedPage: Decodable, Equatable, Identifiable, Sendable {
        let id: UUID
        let title: String
        let filled: Int
        let owned: Int
        let capacity: Int
        let grid: PageGrid

        var progress: PageProgress { PageProgress(owned: owned, wanted: filled - owned, capacity: capacity) }
    }

    let kind: ShareKind
    let token: String
    let id: UUID
    let title: String
    let description: String?
    let ownerUsername: String?
    let pages: [SharedPage]

    /// "@ash", or "A collector" when the owner hasn't picked a username.
    var ownerLabel: String { ownerUsername.map { "@\($0)" } ?? "A collector" }

    /// "3 pages · 14 of 27 owned"
    var summary: String {
        let owned = pages.map(\.owned).reduce(0, +)
        let filled = pages.map(\.filled).reduce(0, +)
        let count = kind == .binder ? "\(pages.count) page\(pages.count == 1 ? "" : "s") · " : ""
        return "\(count)\(owned) of \(filled) owned"
    }
}

/// Share link URLs. Links point at the website so they open for anyone; the
/// app claims them as universal links, and `mybinder://` opens the app from
/// the web viewer itself (a page can't hand its own domain to the app).
enum ShareURL {
    static let host = "mybinder.tamago.studio"
    static let scheme = "mybinder"

    static func web(token: String) -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = "/s/"
        components.queryItems = [URLQueryItem(name: "t", value: token)]
        return components.url!
    }

    /// The token in a share link, from https://mybinder.tamago.studio/s/?t=…
    /// or mybinder://s?t=…, or nil for any other URL.
    static func token(in url: URL) -> String? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        let isWeb = ["https", "http"].contains(components.scheme?.lowercased() ?? "")
            && components.host?.lowercased() == host
            && (components.path == "/s/" || components.path == "/s")
        let isApp = components.scheme?.lowercased() == scheme
            && (components.host == "s" || components.path == "/s" || components.path == "s")
        guard isWeb || isApp else { return nil }
        guard let token = components.queryItems?.first(where: { $0.name == "t" })?.value,
              isValid(token) else { return nil }
        return token
    }

    /// Tokens are 12-32 letters and digits (the server's check).
    static func isValid(_ token: String) -> Bool {
        (12...32).contains(token.count) && token.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
    }
}

/// Makes, stops and reads share links.
protocol ShareService: Sendable {
    func link(for kind: ShareKind, id: UUID) async throws -> URL
    func stopSharing(_ kind: ShareKind, id: UUID) async throws
    /// Nil when the link was stopped or what it pointed at is gone.
    func item(token: String) async throws -> SharedItem?
}

struct SupabaseShareService: ShareService {
    let http: SupabaseHTTP
    /// Nil when signed out: reading a link needs no account.
    let accessToken: @Sendable () async -> String?

    func link(for kind: ShareKind, id: UUID) async throws -> URL {
        let data = try await http.rpc("create_share_link", ["kind": kind.rawValue, "target": id.uuidString],
                                      bearer: await accessToken())
        guard let token = try JSONDecoder().decode(String?.self, from: data), ShareURL.isValid(token) else {
            throw SupabaseError.invalidResponse
        }
        return ShareURL.web(token: token)
    }

    func stopSharing(_ kind: ShareKind, id: UUID) async throws {
        _ = try await http.rpc("stop_sharing", ["kind": kind.rawValue, "target": id.uuidString], bearer: await accessToken())
    }

    func item(token: String) async throws -> SharedItem? {
        let data = try await http.rpc("shared_item", ["token": token], bearer: await accessToken())
        return try JSONDecoder().decode(SharedItem?.self, from: data)
    }
}

/// Offline stand-in for UI tests and builds without a backend: one sample
/// binder behind the token "SampleBinder1", one page behind "SamplePage01".
struct FixtureShareService: ShareService {
    static let binderToken = "SampleBinder1"
    static let pageToken = "SamplePage01"

    func link(for kind: ShareKind, id: UUID) async throws -> URL {
        ShareURL.web(token: kind == .binder ? Self.binderToken : Self.pageToken)
    }

    func stopSharing(_ kind: ShareKind, id: UUID) async throws {}

    func item(token: String) async throws -> SharedItem? {
        let pages = FixtureDiscoveryService().pages.prefix(3).map {
            SharedItem.SharedPage(id: $0.id, title: $0.title, filled: $0.filled, owned: $0.owned,
                                  capacity: $0.capacity, grid: $0.grid)
        }
        switch token {
        case Self.binderToken:
            return SharedItem(kind: .binder, token: token, id: UUID(), title: "Sample binder",
                              description: nil, ownerUsername: "ash", pages: Array(pages))
        case Self.pageToken:
            guard let page = pages.first else { return nil }
            return SharedItem(kind: .page, token: token, id: page.id, title: page.title,
                              description: nil, ownerUsername: "ash", pages: [page])
        default:
            return nil
        }
    }
}

private struct ShareServiceKey: EnvironmentKey {
    static let defaultValue: any ShareService = FixtureShareService()
}

extension EnvironmentValues {
    var sharing: any ShareService {
        get { self[ShareServiceKey.self] }
        set { self[ShareServiceKey.self] = newValue }
    }
}

/// Saves what a link shows into the viewer's own binders, on this device.
/// Of someone else's cards, the ones you own go in as owned and the rest as
/// wanted, and the copy says who it came from; your own link copies as-is.
@MainActor
struct SharedCopier {
    let context: ModelContext

    private var ownedPrintings: Set<String> {
        AlreadyOwned.printings(in: ((try? context.fetch(FetchDescriptor<Page>())) ?? []).map(\.grid))
    }

    /// A new binder holding a copy of every shared page.
    @discardableResult
    func copyBinder(_ item: SharedItem, isOwn: Bool) -> Binder {
        let store = BinderStore(context: context)
        let binder = store.createBinder(title: item.title, layout: item.pages.first?.grid.layout ?? .default)
        for page in item.pages {
            copy(page, from: item, isOwn: isOwn, into: binder)
        }
        return binder
    }

    /// A copy of one shared page at the end of `binder`.
    @discardableResult
    func copy(_ page: SharedItem.SharedPage, from item: SharedItem, isOwn: Bool, into binder: Binder) -> Page {
        let order = (binder.pages.map(\.sortOrder).max() ?? -1) + 1
        let binderSize = binder.pages.isEmpty ? nil : binder.pageLayout
        let copy = Page(title: BinderStore.cleanTitle(page.title, fallback: "Page \(binder.pages.count + 1)"),
                        layout: page.grid.layout, sortOrder: order)
        copy.grid = isOwn ? page.grid.duplicated() : page.grid.savedCopy(owning: ownedPrintings)
        if !isOwn { copy.sourceCreatorUsername = item.ownerUsername }
        // Pages follow their binder's size; cards that don't fit go to the bank.
        if let binderSize { copy.resize(to: binderSize) }
        context.insert(copy)
        copy.binder = binder
        BinderStore(context: context).persist()
        return copy
    }
}
