import XCTest
@testable import Bindle

/// PRD v1.4 D: a page as a picture and a binder as a checklist.
final class ExportTests: XCTestCase {
    private func card(_ id: String, _ name: String, set: String, number: String, language: CardLanguage = .en) -> CardRef {
        CardRef(id: id, name: name, setName: set, number: number, language: language)
    }

    private var pages: [BinderChecklist.Page] {
        var first = PageGrid(layout: .pocket4)
        first.setCard(card("base1-4", "Charizard", set: "Base Set", number: "4"), at: 0, state: .owned)
        first.setCard(card("x", "Mr. Mime, \"the mime\"", set: "Jungle", number: "6"), at: 2)
        var second = PageGrid(layout: .pocket9)
        second.setCard(card("SV2a-025", "ピカチュウ", set: "ポケモンカード151", number: "025", language: .ja), at: 4, state: .owned)
        return [.init(title: "Page 1", grid: first), .init(title: "Holos, mostly", grid: second)]
    }

    func testChecklistListsEveryCardInPageAndPocketOrder() {
        let checklist = BinderChecklist(binderTitle: "Pulls", pages: pages)
        XCTAssertEqual(checklist.rows, [
            ["Page 1", "1", "Base Set", "4", "Charizard", "EN", "Owned", "1", ""],
            ["Page 1", "3", "Jungle", "6", "Mr. Mime, \"the mime\"", "EN", "Wanted", "", ""],
            ["Holos, mostly", "5", "ポケモンカード151", "025", "ピカチュウ", "JA", "Owned", "1", ""],
        ], "empty pockets are left out")
    }

    func testChecklistCSVQuotesCommasAndQuotes() {
        let csv = BinderChecklist(binderTitle: "Pulls", pages: pages).csv
        let lines = csv.components(separatedBy: "\r\n")
        XCTAssertEqual(lines[0], "Page,Pocket,Set,Number,Name,Language,Status,Quantity,Condition")
        XCTAssertEqual(lines[1], "Page 1,1,Base Set,4,Charizard,EN,Owned,1,")
        XCTAssertEqual(lines[2], "Page 1,3,Jungle,6,\"Mr. Mime, \"\"the mime\"\"\",EN,Wanted,,")
        XCTAssertEqual(lines[3], "\"Holos, mostly\",5,ポケモンカード151,025,ピカチュウ,JA,Owned,1,")
        XCTAssertEqual(lines.last, "", "ends with a line break")
        XCTAssertEqual(lines.count, 5)
    }

    func testChecklistFileNameIsSafe() {
        XCTAssertEqual(BinderChecklist(binderTitle: "Pulls", pages: []).fileName, "Pulls checklist.csv")
        XCTAssertEqual(BinderChecklist(binderTitle: "A/B: \"Best\"", pages: []).fileName, "AB Best checklist.csv")
        XCTAssertEqual(BinderChecklist(binderTitle: "  ", pages: []).fileName, "Binder checklist.csv")
    }

    @MainActor
    func testPageImageIsPhoneWidthAtThreeTimesAndTallerForMorePockets() throws {
        func render(_ layout: PageLayout) throws -> UIImage {
            var grid = PageGrid(layout: layout)
            grid.setCard(card("base1-4", "Charizard", set: "Base Set", number: "4"), at: 0, state: .owned)
            grid.setCard(card("base1-58", "Pikachu", set: "Base Set", number: "58"), at: 1)
            let page = ExportedPage(title: "Starters", binderTitle: "Pulls", creator: "ash", grid: grid)
            return try XCTUnwrap(PageImageExport.render(page))
        }
        let nine = try render(.pocket9)
        let attachment = XCTAttachment(image: nine)
        attachment.name = "export-page-png"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertEqual(nine.size.width * nine.scale, 1170, "390 points at 3x")
        XCTAssertEqual(nine.scale, 3)
        XCTAssertGreaterThan(nine.size.height, nine.size.width, "a 9-pocket page is taller than wide")
        let four = try render(.pocket4)
        let twelve = try render(.pocket12)
        XCTAssertEqual(four.size.width, nine.size.width)
        XCTAssertEqual(twelve.size.width, nine.size.width)
        XCTAssertLessThan(twelve.size.height, nine.size.height, "12-pocket is 4 across x 3 down, so its pockets are smaller")
        XCTAssertLessThan(twelve.size.height, four.size.height)
    }

    @MainActor
    func testPageImageFileIsAPNGNamedAfterThePage() throws {
        let page = ExportedPage(title: "Eevee/friends", binderTitle: nil, creator: nil, grid: PageGrid(layout: .pocket4))
        let url = try XCTUnwrap(PageImageExport.file(for: page))
        XCTAssertEqual(url.lastPathComponent, "Eeveefriends.png")
        let data = try Data(contentsOf: url)
        XCTAssertEqual(Array(data.prefix(4)), [0x89, 0x50, 0x4E, 0x47], "PNG signature")
    }
}
