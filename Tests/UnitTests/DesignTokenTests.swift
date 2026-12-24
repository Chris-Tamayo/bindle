import SwiftUI
import UIKit
import XCTest
@testable import Bindle

final class DesignTokenTests: XCTestCase {
    func testHexParsing() {
        let rgb = RGB(hex: 0x334155)
        XCTAssertEqual(rgb.red, 0x33 / 255.0, accuracy: 0.0001)
        XCTAssertEqual(rgb.green, 0x41 / 255.0, accuracy: 0.0001)
        XCTAssertEqual(rgb.blue, 0x55 / 255.0, accuracy: 0.0001)
    }

    func testSpacingIsOnTheFourPointGrid() {
        let steps = [BindleSpacing.xxs, BindleSpacing.xs, BindleSpacing.row, BindleSpacing.sm,
                     BindleSpacing.md, BindleSpacing.lg, BindleSpacing.xl, BindleSpacing.pageMargin]
        for value in steps {
            XCTAssertEqual(value.truncatingRemainder(dividingBy: 4), 0, "\(value) is off the 4pt grid")
        }
    }

    /// WCAG AA (4.5:1) for all text tokens on both backgrounds, light and dark.
    /// The UI accessibility audit's pixel-sampled contrast check is excluded
    /// in favor of this exact check.
    func testTextContrastMeetsWCAGAA() {
        for text in [BindleHex.ink, BindleHex.secondaryInk, BindleHex.accent, BindleHex.error, BindleHex.success] {
            for back in [BindleHex.background, BindleHex.surface] {
                let light = RGB(hex: text.light).contrast(with: RGB(hex: back.light))
                let dark = RGB(hex: text.dark).contrast(with: RGB(hex: back.dark))
                XCTAssertGreaterThanOrEqual(light, 4.5, String(format: "light %06X on %06X", text.light, back.light))
                XCTAssertGreaterThanOrEqual(dark, 4.5, String(format: "dark %06X on %06X", text.dark, back.dark))
            }
        }
    }

    /// The sign-in buttons are ink text on `quietFill`.
    func testInkReadsOnTheQuietFill() {
        let ink = BindleHex.ink, fill = BindleHex.quietFill
        XCTAssertGreaterThanOrEqual(RGB(hex: ink.light).contrast(with: RGB(hex: fill.light)), 4.5)
        XCTAssertGreaterThanOrEqual(RGB(hex: ink.dark).contrast(with: RGB(hex: fill.dark)), 4.5)
    }

    /// WCAG 1.4.11: field, chip and option outlines are at least 3:1 against
    /// the page and the field fill, light and dark. Dividers (`hairline`) are exempt.
    func testControlOutlinesMeetNonTextContrast() {
        let border = BindleHex.fieldBorder
        for back in [BindleHex.background, BindleHex.surface] {
            let light = RGB(hex: border.light).contrast(with: RGB(hex: back.light))
            let dark = RGB(hex: border.dark).contrast(with: RGB(hex: back.dark))
            XCTAssertGreaterThanOrEqual(light, 3, String(format: "light %06X on %06X", border.light, back.light))
            XCTAssertGreaterThanOrEqual(dark, 3, String(format: "dark %06X on %06X", border.dark, back.dark))
        }
    }

    /// The white knob and the row behind both stand out from a switch that's on.
    func testSwitchReadsInLightAndDark() {
        let track = BindleHex.switchOn
        let back = BindleHex.background
        for (track, back) in [(track.light, back.light), (track.dark, back.dark)] {
            XCTAssertGreaterThanOrEqual(RGB(hex: track).contrast(with: RGB(hex: 0xFFFFFF)), 3)
            XCTAssertGreaterThanOrEqual(RGB(hex: track).contrast(with: RGB(hex: back)), 3)
        }
    }

    /// The scan screen's card frame and its message sit on the black camera area.
    func testCameraGuideReadsOnTheCameraBackground() {
        let guide = BindleHex.cameraGuide
        let back = BindleHex.cameraBackground
        XCTAssertGreaterThanOrEqual(RGB(hex: guide.light).contrast(with: RGB(hex: back.light)), 4.5)
        XCTAssertGreaterThanOrEqual(RGB(hex: guide.dark).contrast(with: RGB(hex: back.dark)), 4.5)
    }

    func testMinimumTapTarget() {
        XCTAssertGreaterThanOrEqual(BindleMetrics.minTapTarget, 44)
    }

    func testFiveTabsInOrder() {
        XCTAssertEqual(AppTab.allCases.map(\.title), ["Discover", "Search", "Collection", "Wishlist", "Profile"])
    }

    /// Inter ships in the app and every face the type scale uses loads.
    func testInterFacesAreBundled() {
        for name in [InterFace.regular, InterFace.medium, InterFace.semibold, InterFace.bold] {
            XCTAssertNotNil(UIFont(name: name, size: 15), "\(name) is registered")
        }
        XCTAssertEqual(InterFace.name(for: .semibold), "Inter-SemiBold")
        XCTAssertEqual(InterFace.name(for: .light), "Inter-Regular", "lighter weights use Regular")
        XCTAssertEqual(InterFace.name(for: .black), "Inter-Bold")
        XCTAssertEqual(InterFace.size(for: .subheadline), 15)
    }

    /// Text on the accent fill (owned badges, selected options) meets 4.5:1.
    func testTextOnAccentFillMeetsWCAGAA() {
        let fill = BindleHex.accentFill, text = BindleHex.onAccent
        XCTAssertGreaterThanOrEqual(RGB(hex: text.light).contrast(with: RGB(hex: fill.light)), 4.5)
        XCTAssertGreaterThanOrEqual(RGB(hex: text.dark).contrast(with: RGB(hex: fill.dark)), 4.5)
    }

    /// A card you don't own is the same gray in light and dark, and on a
    /// black or white page: nothing behind it shows through.
    @MainActor
    func testMissingCardFadeLooksTheSameOnEveryPage() throws {
        func pixel(on page: Color, _ scheme: ColorScheme) throws -> [UInt8] {
            let view = Color(light: 0xCC3322, dark: 0xCC3322)
                .frame(width: 60, height: 84)
                .missingCardFade(true)
                .background(page)
                .environment(\.colorScheme, scheme)
            let image = try XCTUnwrap(ImageRenderer(content: view).cgImage)
            let context = try XCTUnwrap(CGContext(
                data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            // Only the middle of the card, away from its rounded corners.
            context.draw(image, in: CGRect(x: -30, y: -42, width: 60, height: 84))
            let bytes = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
            return (0..<4).map { bytes[$0] }
        }
        let onWhite = try pixel(on: .white, .light)
        let onBlack = try pixel(on: .black, .dark)
        XCTAssertEqual(onWhite, onBlack)
        XCTAssertNotEqual(onWhite, [0, 0, 0, 0], "the card was drawn")
    }
}
