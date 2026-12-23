import Observation
import UIKit

/// A pocket's photo and what was read on it, before any lookup.
struct PocketReading: Sendable {
    let index: Int
    let photo: UIImage
    let reading: ScanReading
}

/// One pocket of a scanned page, as the review grid shows it.
struct PocketScan: Identifiable, Equatable {
    enum Status: Equatable {
        /// No text in the pocket: left alone.
        case empty
        /// Read and matched; `candidates` best first.
        case matched
        /// Something was read, but no card matched it.
        case noMatch
        /// The catalog couldn't be reached for this pocket.
        case failed
    }

    let index: Int
    let photo: UIImage
    let reading: ScanReading
    var status: Status
    var candidates: [ScanCandidate] = []
    /// The card to add: the best match when confident, else nil until the
    /// user picks one (PRD E: low confidence asks, never guesses).
    var chosen: CardRef?
    /// Added on save. Off for empty pockets, unpicked ones and cards you own.
    var include = false
    /// You own it already: not added to another page unless turned on.
    var alreadyOwned = false
    /// The card is known but which version of it isn't: the likeliest is
    /// chosen and marked, for the user to check.
    var versionUnsure = false

    var id: Int { index }
    var isConfident: Bool { (candidates.first?.score ?? 0) >= ScanMatcher.confidentScore }
    /// Needs the user: a read with no pick yet, or an uncertain version.
    var needsReview: Bool { status != .empty && (chosen == nil || versionUnsure) }
    /// This card in other sets, stamps and foils, itself included.
    var versions: [ScanCandidate] { ScanVersions.all(in: candidates, for: reading) }
}

/// A whole-page scan (PRD v1.4 E, free, on the device): photo in, a pocket
/// grid of matches out, reviewed before anything is saved.
@MainActor
@Observable
final class PageScanModel {
    enum Phase: Equatable {
        case camera
        /// Reading pocket `done` of `total`.
        case reading(done: Int, total: Int)
        /// Looking up pocket `done` of `total` in the catalog.
        case matching(done: Int, total: Int)
        case review
    }

    private(set) var phase: Phase = .camera
    var layout: PageLayout
    private(set) var pockets: [PocketScan] = []

    private let lookup: ScanLookup
    private let analytics: Analytics?
    /// What you own, to flag cards you have already.
    private let owned: () -> OwnedSet
    /// Filling a blank page as scanned: every card goes in, also ones you own
    /// and repeats.
    let fillsPage: Bool
    /// "I own these cards", when filling a page.
    var marksOwned = true

    init(catalog: any CardCatalog, analytics: Analytics? = nil, layout: PageLayout = .pocket9, fillsPage: Bool = false,
         owned: @escaping () -> OwnedSet = { OwnedSet() },
         loadImage: @escaping @Sendable (URL) async -> UIImage? = { await CardImageLoader.shared.image(for: $0) }) {
        self.lookup = ScanLookup(catalog: catalog, loadImage: loadImage)
        self.analytics = analytics
        self.layout = layout
        self.fillsPage = fillsPage
        self.owned = owned
    }

    /// Cards that will be added, in pocket order.
    var selected: [PocketScan] { pockets.filter { $0.include && $0.chosen != nil } }
    /// Pockets with a card in the photo that will stay empty.
    var leftEmpty: Int { pockets.filter { $0.status != .empty && !($0.include && $0.chosen != nil) }.count }
    var reviewCount: Int { pockets.filter(\.needsReview).count }

    func scan(_ photo: UIImage) async {
        analytics?.track(.scanStarted, ["kind": "page"])
        phase = .reading(done: 0, total: layout.capacity)
        let images = await PageSplitter.split(photo, layout: layout)
        phase = .reading(done: 0, total: images.count)
        let readings = await Self.read(images, readers: Self.readerCount()) { done in
            phase = .reading(done: done, total: images.count)
        }
        await match(readings)
    }

    /// Text recognition is the heaviest step: a few pockets at a time, at
    /// utility priority, so the screen (and VoiceOver) stay responsive on a
    /// phone with few cores. One reader per spare core, at most two.
    nonisolated static func readerCount(cores: Int = ProcessInfo.processInfo.activeProcessorCount) -> Int {
        max(1, min(2, cores - 1))
    }

    /// Reads every pocket off the main actor, `readers` at a time, and reports
    /// each finished pocket. Readings come back in pocket order.
    nonisolated static func read(
        _ images: [PocketImage], readers: Int,
        recognize: @escaping @Sendable (UIImage) -> [OCRLine] = { CardRecognizer.recognizeText($0) },
        progress: @MainActor (Int) -> Void
    ) async -> [PocketReading] {
        var readings: [PocketReading] = []
        await withTaskGroup(of: PocketReading.self) { group in
            var pending = images[...]
            func startNext() {
                guard let image = pending.popFirst() else { return }
                group.addTask(priority: .utility) {
                    PocketReading(index: image.index, photo: image.image, reading: ScanTextParser.parse(recognize(image.image)))
                }
            }
            for _ in 0..<readers { startNext() }
            for await reading in group {
                readings.append(reading)
                await progress(readings.count)
                startNext()
            }
        }
        return readings.sorted { $0.index < $1.index }
    }

    /// Lookups for each pocket's reading. Separate from `scan` so tests can
    /// feed readings without Vision.
    func match(_ readings: [PocketReading]) async {
        let owned = self.owned()
        var results: [PocketScan] = []
        for (done, item) in readings.enumerated() {
            phase = .matching(done: done, total: readings.count)
            var pocket = PocketScan(index: item.index, photo: item.photo, reading: item.reading, status: .empty)
            if !item.reading.isEmpty {
                do {
                    pocket.candidates = try await lookup.candidates(for: item.reading, photo: item.photo)
                    pocket.status = pocket.candidates.isEmpty ? .noMatch : .matched
                } catch {
                    pocket.status = .failed
                }
                if pocket.status == .matched, pocket.isConfident, let best = pocket.candidates.first {
                    choose(best.card, for: &pocket, owned: owned)
                    pocket.versionUnsure = !ScanVersions.unsure(in: pocket.candidates, for: item.reading).isEmpty
                }
            }
            results.append(pocket)
        }
        // The same printing in two pockets: the second waits for an opt-in.
        var seen = Set<String>()
        for index in results.indices where !fillsPage {
            guard let key = results[index].chosen?.printingKey else { continue }
            if !seen.insert(key).inserted { results[index].include = false }
        }
        pockets = results
        phase = .review
        analytics?.track(.scanMatched, [
            "kind": "page", "cards": "\(results.filter { $0.status != .empty }.count)",
            "confident": "\(results.filter { $0.chosen != nil }.count)",
        ])
    }

    /// The user's pick for a pocket (an alternative, or a searched card).
    func pick(_ card: CardRef, forPocket index: Int) {
        guard let position = pockets.firstIndex(where: { $0.index == index }) else { return }
        choose(card, for: &pockets[position], owned: self.owned())
        pockets[position].versionUnsure = false
        if pockets[position].status != .matched { pockets[position].status = .matched }
    }

    func setIncluded(_ include: Bool, pocket index: Int) {
        guard let position = pockets.firstIndex(where: { $0.index == index }), pockets[position].chosen != nil else { return }
        pockets[position].include = include
    }

    /// Back to the camera for another page.
    func retake() {
        pockets = []
        phase = .camera
    }

    func saved(count: Int, to destination: String) {
        analytics?.track(.scanAdded, ["kind": "page", "cards": "\(count)", "to": destination])
    }

    private func choose(_ card: CardRef, for pocket: inout PocketScan, owned: OwnedSet) {
        pocket.chosen = card
        pocket.alreadyOwned = owned.covers(card)
        pocket.include = fillsPage || !pocket.alreadyOwned
    }
}
