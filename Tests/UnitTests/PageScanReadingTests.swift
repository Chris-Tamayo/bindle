import XCTest
@testable import Bindle

/// Reading pockets must not swamp a phone with few cores (CI: 3 cores, no GPU).
final class PageScanReadingTests: XCTestCase {
    func testAtMostTwoReadersAndOneSpareCoreForTheScreen() {
        XCTAssertEqual(PageScanModel.readerCount(cores: 1), 1)
        XCTAssertEqual(PageScanModel.readerCount(cores: 2), 1, "one core stays free for the screen")
        XCTAssertEqual(PageScanModel.readerCount(cores: 3), 2)
        XCTAssertEqual(PageScanModel.readerCount(cores: 12), 2, "never more than two at once")
    }

    @MainActor
    func testPocketsAreReadOffTheMainActorAFewAtATimeWithProgress() async {
        let tracker = ConcurrencyTracker()
        let images = (0..<9).map { PocketImage(index: $0, image: UIImage(), foundCard: true) }
        var progress: [Int] = []
        let readings = await PageScanModel.read(images, readers: 2, recognize: { _ in
            tracker.enter(onMain: Thread.isMainThread)
            Thread.sleep(forTimeInterval: 0.02)
            tracker.leave()
            return ScanReading()
        }, progress: { progress.append($0) })

        XCTAssertEqual(readings.map(\.index), Array(0..<9), "back in pocket order")
        XCTAssertEqual(progress, Array(1...9), "one small update per pocket")
        XCTAssertLessThanOrEqual(tracker.peak, 2, "no more than two pockets read at once")
        XCTAssertFalse(tracker.ranOnMain, "recognition never runs on the main thread")
    }
}

private final class ConcurrencyTracker: @unchecked Sendable {
    private let lock = NSLock()
    private var running = 0
    private(set) var peak = 0
    private(set) var ranOnMain = false

    func enter(onMain: Bool) {
        lock.lock()
        running += 1
        peak = max(peak, running)
        if onMain { ranOnMain = true }
        lock.unlock()
    }

    func leave() {
        lock.lock()
        running -= 1
        lock.unlock()
    }
}
