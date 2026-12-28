import Foundation

/// Errors from Supabase calls, with the server's message when it sent one.
enum SupabaseError: Error, Equatable {
    /// The phone has no connection.
    case offline
    /// The server didn't answer, though the phone has a connection.
    case unreachable
    case unauthorized
    /// A Postgres/PostgREST error the user should see (e.g. "That username is taken.").
    case message(String)
    case server(status: Int)
    case invalidResponse
}

/// Minimal Supabase REST client: PostgREST RPCs and GoTrue auth endpoints.
/// No SDK; the app only needs a handful of calls.
struct SupabaseHTTP: Sendable {
    let baseURL: URL
    let anonKey: String
    var session: URLSession = .shared

    func post(_ path: String, query: [URLQueryItem] = [], json: Any, bearer: String? = nil) async throws -> Data {
        var request = try request(path, query: query, bearer: bearer)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: json)
        return try await send(request)
    }

    /// Reads a public table or view through PostgREST.
    func get(_ path: String, query: [URLQueryItem] = [], bearer: String? = nil) async throws -> Data {
        var request = try request(path, query: query, bearer: bearer)
        request.httpMethod = "GET"
        return try await send(request)
    }

    private func request(_ path: String, query: [URLQueryItem], bearer: String?) throws -> URLRequest {
        var components = URLComponents(url: baseURL.appending(path: path), resolvingAgainstBaseURL: false)
        if !query.isEmpty { components?.queryItems = query }
        guard let url = components?.url else { throw SupabaseError.invalidResponse }

        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        // The project key goes in `apikey`. Publishable keys (sb_publishable_...)
        // aren't JWTs, so Authorization carries only a signed-in user's token.
        request.setValue(anonKey, forHTTPHeaderField: "apikey")
        if let bearer {
            request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
        } else if anonKey.hasPrefix("eyJ") {
            // Legacy anon keys are JWTs and may also be sent as the bearer.
            request.setValue("Bearer \(anonKey)", forHTTPHeaderField: "Authorization")
        }
        return request
    }

    private func send(_ request: URLRequest) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError where Self.offlineCodes.contains(error.code) {
            throw SupabaseError.offline
        } catch let error as URLError where Self.unreachableCodes.contains(error.code) {
            throw SupabaseError.unreachable
        }
        guard let http = response as? HTTPURLResponse else { throw SupabaseError.invalidResponse }
        if (200..<300).contains(http.statusCode) { return data }
        if let message = Self.message(in: data) { throw SupabaseError.message(message) }
        if http.statusCode == 401 || http.statusCode == 403 { throw SupabaseError.unauthorized }
        throw SupabaseError.server(status: http.statusCode)
    }

    /// Calls a Postgres function through PostgREST.
    func rpc(_ function: String, _ params: [String: Any] = [:], bearer: String?) async throws -> Data {
        try await post("rest/v1/rpc/\(function)", json: params, bearer: bearer)
    }

    /// User-facing messages raised by our SQL functions (errcode P0001), or
    /// GoTrue's error description.
    static func message(in data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if object["code"] as? String == "P0001", let message = object["message"] as? String { return message }
        return object["error_description"] as? String ?? object["msg"] as? String
    }

    /// The phone itself has no connection.
    static let offlineCodes: Set<URLError.Code> = [
        .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff,
    ]

    /// The phone has a connection, but the server didn't answer. That also
    /// happens when our server is down, so it isn't "You're offline".
    static let unreachableCodes: Set<URLError.Code> = [
        .networkConnectionLost, .timedOut, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed,
    ]
}

/// Dates as Postgres/PostgREST write them: ISO 8601 with 0-6 fractional digits.
enum SupabaseDate {
    static func parse(_ string: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        if let date = withFraction.date(from: string) ?? plain.date(from: string) { return date }
        // Trim microseconds to milliseconds: 10:00:00.123456+00:00 -> 10:00:00.123+00:00
        let trimmed = string.replacingOccurrences(of: #"(\.\d{3})\d+"#, with: "$1", options: .regularExpression)
        return withFraction.date(from: trimmed)
    }

    static func format(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let string = try container.decode(String.self)
            guard let date = parse(string) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Bad date \(string)")
            }
            return date
        }
        return decoder
    }()

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(format(date))
        }
        return encoder
    }()
}
