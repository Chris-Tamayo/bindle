import XCTest
@testable import Bindle

/// Correcting names read nearly right. The misreads are real, from
/// scripts/page-check.sh.
final class CardNamesTests: XCTestCase {
    private let names = CardNames([
        "Palafin", "Palafin ex", "Vaporeon", "Vaporeon ★", "Vaporeon V",
        "Lumineon V", "Blastoise ex", "Dark Blastoise", "Mew", "Mewtwo VSTAR", "Mewtwo", "Mimikyu", "Eevee",
        "Pikachu", "Raichu", "ハギギシリ", "ウパー", "ズバット", "ソウブレイズ", "リザードンex", "リザード", "サメハダー", "ポケモンブリーダーの育成",
    ])

    func testNearlyRightNamesAreCorrected() {
        for (read, name) in ["Palatin": "Palafin", "Palatin ex": "Palafin ex",
                             "Vaporcon V": "Vaporeon V", "Vaporeony": "Vaporeon V", "LumineonVA": "Lumineon V",
                             "MewtwOVSTAR": "Mewtwo VSTAR", "Manikyu": "Mimikyu",
                             "Fevee": "Eevee", "ハキキシリ": "ハギギシリ", "ウバー": "ウパー", "ズパット": "ズバット", "ソウプレイズ": "ソウブレイズ",
                             "ポケモンプリーダーの育成": "ポケモンブリーダーの育成"] {
            XCTAssertEqual(names.closest(to: read), name, read)
        }
    }

    func testRightNamesStayAndFarOnesArentGuessed() {
        for name in ["Mew", "Palafin ex", "Blastoise", "リザード", "リザードンex", "Dark Blastoise"] {
            XCTAssertEqual(names.closest(to: name), name)
        }
        for read in ["Men", "Gengar", "Thunder", "カビゴン", "igns_please_share"] { XCTAssertNil(names.closest(to: read), read) }
    }

    func testANameInsideALongerLine() {
        XCTAssertEqual(names.inside("STAGLZ Blastoise"), "Blastoise")
        XCTAssertEqual(names.inside("クプミッサメハダー"), "サメハダー")
        XCTAssertNil(names.inside("Luminous Sign"))
        XCTAssertNil(names.inside("Mewling"), "too short to tell")
    }

    func testTheNameLineIsTheOneOnACard() {
        func line(_ text: String, _ y: CGFloat, _ height: CGFloat) -> OCRLine {
            OCRLine(text, box: CGRect(x: 0.1, y: y, width: 0.4, height: height))
        }
        let lines = [line("HD7O€", 0.05, 0.06), line("Xqzrt", 0.2, 0.05), line("Palatin", 0.05, 0.045), line("Jet Punch", 0.6, 0.04)]
        XCTAssertEqual(ScanTextParser.parse(lines, names: names).name, "Palafin")
        XCTAssertEqual(ScanTextParser.parse(lines, names: CardNames([])).name, "Xqzrt", "no list: the biggest line")
    }

    @MainActor
    func testTheAppHasTheList() {
        XCTAssertTrue(CardNames.shared.knows("Blastoise ex"))
        XCTAssertTrue(CardNames.shared.knows("ハギギシリ"))
        XCTAssertEqual(CardNames.shared.closest(to: "Pikochu"), "Pikachu")
    }
}
