import XCTest
@testable import Bindle

/// PRD v1.4 K5: one celebration when a page, binder or master set reaches 100% owned.
final class CompletionCelebrationTests: XCTestCase {
    private typealias Snapshot = CompletionCelebration.Snapshot
    private let page1 = UUID(), page2 = UUID(), binderID = UUID()

    private func snapshot(_ first: Bool, _ second: Bool, binder: Bool, masterSet: Bool = false) -> Snapshot {
        Snapshot(
            pages: [.init(id: page1, title: "Holos", isComplete: first), .init(id: page2, title: "Eeveelutions", isComplete: second)],
            binders: [.init(item: .init(id: binderID, title: "Pulls", isComplete: binder), isMasterSet: masterSet, pageIDs: [page1, page2])]
        )
    }

    func testAPageThatJustFilledCelebratesOnce() {
        let found = CompletionCelebration.justCompleted(
            before: snapshot(false, false, binder: false), after: snapshot(true, false, binder: false), shown: []
        )
        XCTAssertEqual(found.milestone?.kind, .page)
        XCTAssertEqual(found.milestone?.title, "Holos")
        XCTAssertEqual(found.milestone?.pageID, page1)
        let again = CompletionCelebration.justCompleted(
            before: snapshot(false, false, binder: false), after: snapshot(true, false, binder: false), shown: found.record
        )
        XCTAssertNil(again.milestone, "never twice for the same page")
    }

    func testNothingAlreadyCompleteOrUnchangedCelebrates() {
        let done = snapshot(true, true, binder: true)
        XCTAssertNil(CompletionCelebration.justCompleted(before: done, after: done, shown: []).milestone)
        XCTAssertNil(CompletionCelebration.justCompleted(
            before: snapshot(true, false, binder: false), after: snapshot(false, false, binder: false), shown: []
        ).milestone, "losing a card isn't a moment")
    }

    func testTheBinderWinsOverThePageThatFinishedIt() {
        let found = CompletionCelebration.justCompleted(
            before: snapshot(true, false, binder: false), after: snapshot(true, true, binder: true), shown: []
        )
        XCTAssertEqual(found.milestone?.kind, .binder)
        XCTAssertEqual(found.milestone?.title, "Pulls")
        XCTAssertEqual(found.milestone?.pageID, page2, "shares the page that finished it")
        XCTAssertTrue(found.record.contains(CompletionCelebration.Milestone.key(.page, page2)), "its page isn't celebrated later")
    }

    func testAMasterSetSaysSo() {
        let found = CompletionCelebration.justCompleted(
            before: snapshot(true, false, binder: false, masterSet: true),
            after: snapshot(true, true, binder: true, masterSet: true), shown: []
        )
        XCTAssertEqual(found.milestone?.kind, .masterSet)
        XCTAssertEqual(found.milestone?.kind.headline, "Master set complete")
    }

    func testFullMeansEveryPocketOwned() {
        XCTAssertTrue(CompletionCelebration.isFull(PageProgress(owned: 9, wanted: 0, capacity: 9)))
        XCTAssertFalse(CompletionCelebration.isFull(PageProgress(owned: 1, wanted: 0, capacity: 9)), "one card isn't a full page")
        XCTAssertFalse(CompletionCelebration.isFull(PageProgress(owned: 8, wanted: 1, capacity: 9)))
        XCTAssertFalse(CompletionCelebration.isFull(PageProgress(owned: 0, wanted: 0, capacity: 0)))
    }

    func testMemoryKeepsWhatWasShown() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "CompletionCelebrationTests"))
        defaults.removePersistentDomain(forName: "CompletionCelebrationTests")
        let memory = CelebrationMemory(defaults: defaults)
        XCTAssertTrue(memory.shown.isEmpty)
        memory.remember(["page-a"])
        memory.remember(["binder-b"])
        XCTAssertEqual(memory.shown, ["page-a", "binder-b"])
    }
}
