import Foundation

/// Card catalog backed by the Supabase `search_cards` and `list_card_sets`
/// functions. Talks to PostgREST directly with the public anon key; the
/// catalog is read-only public data protected by row-level security.
struct SupabaseCardCatalog: CardCatalog {
    let baseURL: URL
    let anonKey: String
    var session: URLSession = .shared
    /// Wait before the one retry of a server error.
    var retryDelay: Duration = .milliseconds(400)

    func search(_ request: CardSearchRequest) async throws -> [CardRef] {
        var body: [String: Any] = [
            "query": request.query,
            "page_size": request.limit,
            "page_offset": request.offset,
        ]
        body["lang"] = request.language?.rawValue ?? NSNull()
        body["set_filter"] = request.setID ?? NSNull()
        let rows: [CardRow] = try await call("search_cards", body: body)
        return rows.map(\.cardRef)
    }

    func sets(language: CardLanguage?) async throws -> [CardSetSummary] {
        let rows: [SetRow] = try await call("list_card_sets", body: ["lang": language?.rawValue ?? NSNull()])
        return rows.compactMap(\.summary)
    }

    func cards(inSet set: CardSetSummary) async throws -> [CardRef] {
        let rows: [CardRow] = try await call("set_cards", body: ["target_set": set.id])
        return rows.map(\.cardRef)
    }

    func artist(of card: CardRef) async throws -> String? {
        struct Row: Decodable { let artist: String? }
        // Bundled fixtures and the oldest saved pages use the TCGdex ID as `id`.
        guard UUID(uuidString: card.id) != nil else { return nil }
        let url = baseURL.appending(path: "rest/v1/cards").appending(queryItems: [
            URLQueryItem(name: "id", value: "eq.\(card.id)"),
            URLQueryItem(name: "select", value: "artist"),
        ])
        let rows: [Row] = try await decode(URLRequest(url: url))
        return rows.first?.artist
    }

    /// Retries a server error once. Under load a search can hit the database's
    /// statement timeout (HTTP 500, Postgres 57014); a moment later it works.
    private func call<T: Decodable>(_ function: String, body: [String: Any]) async throws -> T {
        do {
            return try await send(function, body: body)
        } catch CardCatalogError.server(let status) where status >= 500 {
            try await Task.sleep(for: retryDelay)
            return try await send(function, body: body)
        }
    }

    private func send<T: Decodable>(_ function: String, body: [String: Any]) async throws -> T {
        var urlRequest = URLRequest(url: baseURL.appending(path: "rest/v1/rpc/\(function)"))
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await decode(urlRequest)
    }

    private func decode<T: Decodable>(_ request: URLRequest) async throws -> T {
        var urlRequest = request
        urlRequest.timeoutInterval = 15
        urlRequest.setValue(anonKey, forHTTPHeaderField: "apikey")
        if anonKey.hasPrefix("eyJ") {
            // Only legacy anon keys are JWTs; publishable keys go in `apikey` alone.
            urlRequest.setValue("Bearer \(anonKey)", forHTTPHeaderField: "Authorization")
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: urlRequest)
        } catch let error as URLError where Self.offlineCodes.contains(error.code) {
            throw CardCatalogError.offline
        } catch let error as URLError where Self.unreachableCodes.contains(error.code) {
            throw CardCatalogError.unreachable
        }
        guard let http = response as? HTTPURLResponse else { throw CardCatalogError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else { throw CardCatalogError.server(status: http.statusCode) }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw CardCatalogError.invalidResponse
        }
    }

    private static let offlineCodes: Set<URLError.Code> = [
        .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff,
    ]

    /// The phone has a connection, but the server didn't answer. That also
    /// happens when our server is down, so it isn't "You're offline".
    private static let unreachableCodes: Set<URLError.Code> = [
        .networkConnectionLost, .timedOut, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed,
    ]
}

/// One row of `search_cards`.
struct CardRow: Decodable {
    let id: String
    let tcgdexId: String
    let name: String
    let number: String
    let language: String
    let rarity: String?
    let imageBase: String?
    let setName: String
    /// Printings, from `set_cards` only.
    var variants: [String]?
    /// The printed Japanese name, from `search_cards` only.
    var nameJa: String?

    enum CodingKeys: String, CodingKey {
        case id, name, number, language, rarity, variants
        case tcgdexId = "tcgdex_id"
        case imageBase = "image_base"
        case setName = "set_name"
        case nameJa = "name_ja"
    }

    var cardRef: CardRef {
        CardRef(
            id: id,
            tcgdexId: tcgdexId,
            name: name,
            setName: setName,
            number: number,
            language: CardLanguage(rawValue: language) ?? .en,
            rarity: rarity,
            imageBase: imageBase,
            variants: variants,
            nameJa: nameJa
        )
    }
}

/// One row of `list_card_sets`.
struct SetRow: Decodable {
    let id: String
    let name: String
    let language: String
    let releaseDate: String?
    let totalCards: Int?
    var officialCards: Int?
    var officialImageURL: String?
    var logoURL: String?
    var symbolURL: String?
    var coverImage: String?

    enum CodingKeys: String, CodingKey {
        case id, name, language
        case releaseDate = "release_date"
        case totalCards = "total_cards"
        case officialCards = "official_cards"
        case officialImageURL = "official_image_url"
        case logoURL = "logo_url"
        case symbolURL = "symbol_url"
        case coverImage = "cover_image"
    }

    var summary: CardSetSummary? {
        guard let language = CardLanguage(rawValue: language) else { return nil }
        return CardSetSummary(
            id: id, name: name, language: language, releaseDate: releaseDate, totalCards: totalCards,
            officialCards: officialCards,
            officialImage: officialImageURL, logoBase: logoURL, symbolBase: symbolURL, coverImageBase: coverImage
        )
    }
}
