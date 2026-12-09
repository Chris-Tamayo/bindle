import SwiftUI

private struct DiscoveryKey: EnvironmentKey {
    static let defaultValue: any DiscoveryService = FixtureDiscoveryService()
}

extension EnvironmentValues {
    var discovery: any DiscoveryService {
        get { self[DiscoveryKey.self] }
        set { self[DiscoveryKey.self] = newValue }
    }
}

/// Publish and unpublish a page the user owns (PRD: Publishing).
struct PublishingService: Sendable {
    let http: SupabaseHTTP
    let accessToken: @Sendable () async throws -> String

    func publish(_ pageID: UUID) async throws {
        _ = try await http.rpc("publish_page", ["target": pageID.uuidString], bearer: try await accessToken())
    }

    func unpublish(_ pageID: UUID) async throws {
        _ = try await http.rpc("unpublish_page", ["target": pageID.uuidString], bearer: try await accessToken())
    }
}

private struct SocialKey: EnvironmentKey {
    static let defaultValue: any SocialService = FixtureSocialService()
}

extension EnvironmentValues {
    var social: any SocialService {
        get { self[SocialKey.self] }
        set { self[SocialKey.self] = newValue }
    }
}
