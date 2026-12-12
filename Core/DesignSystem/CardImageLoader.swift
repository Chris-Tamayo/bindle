import SwiftUI
import UIKit

/// Loads and caches card art (thumbnails, detail images, set logos).
///
/// AsyncImage keeps nothing in memory, so every time a grid cell scrolls back
/// into view it decodes the image again and flashes its placeholder. This
/// keeps decoded images in memory, reads card art from the disk cache without
/// asking the server (card art never changes at a given URL), and shares one
/// download between views that ask for the same image at once.
@MainActor
final class CardImageLoader {
    static let shared = CardImageLoader()

    private let memory = NSCache<NSURL, UIImage>()
    private var inFlight: [URL: Task<UIImage?, Never>] = [:]
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
        // Decoded bitmaps: a 245x337 thumbnail is about 330 KB.
        memory.totalCostLimit = 120 * 1024 * 1024
    }

    /// The decoded image if it is already in memory. Synchronous, so a view can
    /// show it on its first frame with no placeholder.
    func cachedImage(for url: URL) -> UIImage? {
        memory.object(forKey: url as NSURL)
    }

    /// The image from memory, the disk cache, or the network; nil on failure.
    func image(for url: URL) async -> UIImage? {
        if let image = cachedImage(for: url) { return image }
        if let task = inFlight[url] { return await task.value }
        let session = self.session
        let task = Task<UIImage?, Never> {
            let request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: 20)
            guard let result = try? await session.data(for: request) else { return nil }
            let (data, response) = result
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) { return nil }
            return await Self.decode(data)
        }
        inFlight[url] = task
        let image = await task.value
        inFlight[url] = nil
        if let image {
            memory.setObject(image, forKey: url as NSURL, cost: Self.cost(of: image))
        }
        return image
    }

    /// Downloads and decodes images ahead of time (feed prefetching).
    func prefetch(_ urls: [URL]) async {
        await withTaskGroup(of: Void.self) { group in
            for url in Set(urls) where cachedImage(for: url) == nil {
                group.addTask { _ = await self.image(for: url) }
            }
        }
    }

    /// Decodes off the main thread, so scrolling doesn't stutter on first draw.
    private nonisolated static func decode(_ data: Data) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            await UIImage(data: data)?.byPreparingForDisplay()
        }.value
    }

    private static func cost(of image: UIImage) -> Int {
        guard let cgImage = image.cgImage else { return 1 }
        return cgImage.bytesPerRow * cgImage.height
    }
}

/// AsyncImage replacement backed by `CardImageLoader`: the same phases, but an
/// image already in memory shows on the first frame, with no placeholder.
struct CachedImage<Content: View>: View {
    let url: URL?
    var transaction = Transaction()
    @ViewBuilder let content: (AsyncImagePhase) -> Content

    @State private var phase: AsyncImagePhase

    init(
        url: URL?,
        transaction: Transaction = Transaction(),
        @ViewBuilder content: @escaping (AsyncImagePhase) -> Content
    ) {
        self.url = url
        self.transaction = transaction
        self.content = content
        let cached = url.flatMap { imageURL in MainActor.assumeIsolated { CardImageLoader.shared.cachedImage(for: imageURL) } }
        _phase = State(initialValue: cached.map { .success(Image(uiImage: $0)) } ?? .empty)
    }

    var body: some View {
        content(phase)
            .task(id: url) { await load() }
    }

    @MainActor private func load() async {
        guard let url else {
            phase = .empty
            return
        }
        if let image = CardImageLoader.shared.cachedImage(for: url) {
            phase = .success(Image(uiImage: image))
            return
        }
        if case .success = phase { phase = .empty }
        let image = await CardImageLoader.shared.image(for: url)
        guard !Task.isCancelled else { return }
        withTransaction(transaction) {
            phase = image.map { .success(Image(uiImage: $0)) } ?? .failure(URLError(.cannotDecodeContentData))
        }
    }
}
