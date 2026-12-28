import Foundation

/// Public page discovery: Discover's list, search by card, creator profiles.
protocol DiscoveryService: Sendable {
    /// Discover's pages. `interests` only label pages "For you"; they never change the order.
    /// `owned` is the catalog IDs of the viewer's cards, for `ownedOnly`.
    func browse(_ request: BrowseRequest, interests: [String], owned: [String]) async throws -> [PublicPage]
    func pages(_ request: PageSearchRequest) async throws -> [PublicPage]
    func creator(username: String) async throws -> CreatorProfile?
    /// A creator's public pages, newest first. The server returns up to 50 at a time.
    func pages(byCreator id: UUID, limit: Int, offset: Int) async throws -> [PublicPage]
    /// A public binder with its public pages, or nil when it isn't public.
    func binder(_ id: UUID) async throws -> PublicBinder?
    /// A creator's public binders, without their pages.
    func binders(byCreator id: UUID) async throws -> [PublicBinder]
}

extension DiscoveryService {
    func binder(_ id: UUID) async throws -> PublicBinder? { nil }
    func binders(byCreator id: UUID) async throws -> [PublicBinder] { [] }
}

/// Discovery over the Supabase functions from the Phase 4 migration. Uses the
/// signed-in user's token when there is one so blocks apply.
struct SupabaseDiscoveryService: DiscoveryService {
    let http: SupabaseHTTP
    var accessToken: @Sendable () async -> String?

    func browse(_ request: BrowseRequest, interests: [String], owned: [String]) async throws -> [PublicPage] {
        var params: [String: Any] = [
            "sort": request.sort.rawValue, "interests": interests,
            "page_size": request.limit, "page_offset": request.offset,
        ]
        if !request.species.isEmpty { params["species"] = request.species }
        if let language = request.language { params["lang"] = language.rawValue }
        if let layout = request.layout { params["layout_filter"] = layout.rawValue }
        if request.ownedOnly { params["owned_ids"] = owned }
        do {
            return try await call("browse_pages", params)
        } catch SupabaseError.server(status: 404) where !request.ownedOnly {
            return try await browseWithoutBrowsePages(request, interests: interests)
        }
    }

    /// A backend without `browse_pages` yet: Popular pages, or a card search.
    private func browseWithoutBrowsePages(_ request: BrowseRequest, interests: [String]) async throws -> [PublicPage] {
        guard request.species.isEmpty else {
            return try await pages(PageSearchRequest(
                match: .species(request.species), sort: request.sort == .newest ? .newest : .saves,
                language: request.language, layout: request.layout, limit: request.limit, offset: request.offset
            ))
        }
        guard request.offset == 0 else { return [] }
        return try await call("shuffle_feed", ["interests": interests, "page_size": request.limit])
    }

    func pages(_ request: PageSearchRequest) async throws -> [PublicPage] {
        var params: [String: Any] = [
            "sort": request.sort.rawValue, "page_size": request.limit, "page_offset": request.offset,
        ]
        switch request.match {
        case .exact(let id): params["card"] = id
        case .species(let name): params["species"] = name
        }
        if let language = request.language { params["lang"] = language.rawValue }
        if let layout = request.layout { params["layout_filter"] = layout.rawValue }
        if request.completeOnly { params["complete"] = true }
        return try await call("pages_with_card", params)
    }

    func creator(username: String) async throws -> CreatorProfile? {
        let data = try await http.rpc("creator_profile", ["name": username], bearer: await accessToken())
        if String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) == "null" { return nil }
        return try? SupabaseDate.decoder.decode(CreatorProfile.self, from: data)
    }

    func pages(byCreator id: UUID, limit: Int, offset: Int) async throws -> [PublicPage] {
        try await call("creator_pages", ["creator": id.uuidString, "page_size": limit, "page_offset": offset])
    }

    func binder(_ id: UUID) async throws -> PublicBinder? {
        let data = try await http.rpc("public_binder", ["target": id.uuidString], bearer: await accessToken())
        if String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) == "null" { return nil }
        return try decode(data)
    }

    func binders(byCreator id: UUID) async throws -> [PublicBinder] {
        try decode(try await http.rpc("creator_binders", ["creator": id.uuidString], bearer: await accessToken()))
    }

    private func decode<T: Decodable>(_ data: Data) throws -> T {
        do {
            return try SupabaseDate.decoder.decode(T.self, from: data)
        } catch {
            throw SupabaseError.invalidResponse
        }
    }

    private func call(_ function: String, _ params: [String: Any]) async throws -> [PublicPage] {
        let data = try await http.rpc(function, params, bearer: await accessToken())
        do {
            return try SupabaseDate.decoder.decode([PublicPage].self, from: data)
        } catch {
            throw SupabaseError.invalidResponse
        }
    }
}

/// Sample public pages built from the bundled cards, for builds without a
/// backend and for UI tests. All are by @mybinder, like the real starter pages.
struct FixtureDiscoveryService: DiscoveryService {
    let pages: [PublicPage]

    /// The one sample binder every sample page sits in.
    static let binderID = UUID(uuidString: "00000000-0000-0000-0000-0000000b1de0")!
    static let seedCreator = UUID(uuidString: "00000000-0000-0000-0000-00000000b1d1")!

    init(pages: [PublicPage]) {
        self.pages = pages
    }

    init(catalog: FixtureCardCatalog = .shared) {
        func card(_ name: String, language: CardLanguage = .en) -> CardRef? {
            catalog.cards.first { $0.name == name && $0.language == language }
        }
        struct Recipe {
            let title: String
            let cards: [String]
            let tags: [String]
            var language: CardLanguage = .en
        }
        let recipes = [
            Recipe(title: "Legendary beasts", cards: ["Entei", "Entei V", "Lugia"], tags: ["beasts", "neo"]),
            Recipe(
                title: "Kanto starters",
                cards: ["Bulbasaur", "Charmander", "Squirtle", "Venusaur", "Charizard", "Blastoise"],
                tags: ["starters"]
            ),
            Recipe(
                title: "Eeveelutions",
                cards: ["Eevee", "Vaporeon", "Jolteon", "Flareon", "Espeon", "Umbreon", "Umbreon V", "Sylveon V"],
                tags: ["eevee"]
            ),
            Recipe(title: "151 favorites", cards: ["Charizard ex", "Pikachu", "Mew ex", "Psyduck", "Gengar", "Mewtwo"], tags: ["151"]),
            Recipe(
                title: "ポケモンカード151",
                cards: ["リザードンex", "ピカチュウ", "ミュウex", "イーブイ", "コダック"],
                tags: ["japanese", "151"],
                language: .ja
            ),
        ]
        let seedCreator = Self.seedCreator
        pages = recipes.enumerated().map { index, recipe in
            var grid = PageGrid(layout: .pocket9)
            for (slot, name) in recipe.cards.enumerated() {
                guard let found = card(name, language: recipe.language) else { continue }
                grid.setCard(found, at: slot, state: slot % 3 == 0 ? .wanted : .owned)
            }
            return PublicPage(
                id: UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", index + 1))!,
                creatorId: seedCreator, creatorUsername: AppBrand.officialUsername,
                title: recipe.title, tags: recipe.tags, layout: "pocket9",
                publishedAt: Date(timeIntervalSince1970: 1_765_000_000 - Double(index) * 86_400),
                saveCount: 0, likeCount: 0, isSeed: true, sourceCreatorUsername: nil,
                filled: grid.progress.filled, owned: grid.progress.owned,
                languages: [recipe.language.rawValue], capacity: 9, grid: grid, binderId: Self.binderID
            )
        }
    }

    /// The samples in their own order (Newest too: they are dated that way).
    /// All are starter pages, so no sort ranks them by saves, as on the server.
    func browse(_ request: BrowseRequest, interests: [String], owned: [String]) async throws -> [PublicPage] {
        let mine = Set(owned)
        func share(_ page: PublicPage) -> Double {
            let cards = page.grid.cards
            return cards.isEmpty ? 0 : Double(cards.filter { mine.contains($0.id) }.count) / Double(cards.count)
        }
        let wanted = Set(interests.map { $0.lowercased() })
        var matches = pages.filter { page in
            (request.species.isEmpty || Self.hasSpecies(request.species, on: page))
                && (request.language == nil || page.languages.contains(request.language!.rawValue))
                && (request.layout == nil || page.capacity == request.layout!.capacity)
                && (!request.ownedOnly || share(page) > 0)
        }
        if request.sort == .owned {
            // Ties keep their order.
            matches = matches.enumerated()
                .sorted { (share($1.element), $0.offset) < (share($0.element), $1.offset) }
                .map(\.element)
        }
        return matches.dropFirst(request.offset).prefix(request.limit).map { page in
            var page = page
            if page.grid.cards.contains(where: { wanted.contains($0.name.lowercased()) }) { page.bucket = "personalized" }
            return page
        }
    }

    /// Whole words, as the server matches: "Entei" finds Entei V, "Ente" doesn't.
    private static func hasSpecies(_ name: String, on page: PublicPage) -> Bool {
        let needle = SearchNormalizer.normalize(name)
        return !needle.isEmpty && page.grid.cards.contains { " \(SearchNormalizer.normalize($0.name)) ".contains(" \(needle) ") }
    }

    func pages(_ request: PageSearchRequest) async throws -> [PublicPage] {
        let matches = pages.filter { page in
            let hit: Bool
            switch request.match {
            case .exact(let id): hit = page.grid.cards.contains { $0.id == id }
            case .species(let name): hit = Self.hasSpecies(name, on: page)
            }
            return hit
                && (request.language == nil || page.languages.contains(request.language!.rawValue))
                && (request.layout == nil || page.capacity == request.layout!.capacity)
                && (!request.completeOnly || page.progress.isComplete)
        }
        return Array(matches.dropFirst(request.offset).prefix(request.limit))
    }

    func creator(username: String) async throws -> CreatorProfile? {
        let theirs = pages.filter { $0.creatorUsername == username }
        guard let first = theirs.first else { return nil }
        return CreatorProfile(
            id: first.creatorId, username: username, joinedAt: theirs.compactMap(\.publishedAt).min() ?? .now,
            pageCount: theirs.count, savesReceived: theirs.reduce(0) { $0 + $1.saveCount },
            likesReceived: theirs.reduce(0) { $0 + $1.likeCount }
        )
    }

    func pages(byCreator id: UUID, limit: Int, offset: Int) async throws -> [PublicPage] {
        Array(pages.filter { $0.creatorId == id }.dropFirst(offset).prefix(limit))
    }

    /// The sample pages' binder, or nil when there are none.
    var sampleBinder: PublicBinder? {
        let inBinder = pages.filter { $0.binderId == Self.binderID }
        guard let first = inBinder.first else { return nil }
        return PublicBinder(
            id: Self.binderID, title: "Starter picks", description: "Sample pages to get you going.",
            creatorId: first.creatorId, creatorUsername: first.creatorUsername, pageCount: inBinder.count,
            updatedAt: first.publishedAt, cover: first.grid, saved: false, pages: inBinder
        )
    }

    func binder(_ id: UUID) async throws -> PublicBinder? {
        id == Self.binderID ? sampleBinder : nil
    }

    func binders(byCreator id: UUID) async throws -> [PublicBinder] {
        guard var binder = sampleBinder, binder.creatorId == id else { return [] }
        binder.pages = nil
        binder.saved = nil
        return [binder]
    }
}
