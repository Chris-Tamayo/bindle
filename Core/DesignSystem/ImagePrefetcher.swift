import Foundation

/// Warms the image cache for card thumbnails the user is about to see, so the
/// next feed page appears with its art already decoded (PRD: feed
/// performance). `CardThumbnail` reads the same cache.
enum ImagePrefetcher {
    static func prefetch(_ urls: [URL]) async {
        await CardImageLoader.shared.prefetch(urls)
    }
}
