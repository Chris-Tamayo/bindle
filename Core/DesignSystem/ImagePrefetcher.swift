import Foundation

/// Warms the shared URL cache for card thumbnails the user is about to see,
/// so the next feed page appears with its art already loaded (PRD: feed
/// performance). AsyncImage reads the same cache.
enum ImagePrefetcher {
    static func prefetch(_ urls: [URL], session: URLSession = .shared) async {
        await withTaskGroup(of: Void.self) { group in
            for url in Set(urls) {
                let request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 15)
                if URLCache.shared.cachedResponse(for: request) != nil { continue }
                group.addTask { _ = try? await session.data(for: request) }
            }
        }
    }
}
