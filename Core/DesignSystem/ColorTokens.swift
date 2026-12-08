import SwiftUI
import UIKit

/// Bindle color tokens (PRD: Design system). Feature views must use these,
/// never hard-coded colors. One accent only; card art is the only saturated color.
enum BindleColor {
    static let background = Color(light: 0xFAFAF8, dark: 0x121212)
    static let surface = Color(light: 0xFFFFFF, dark: 0x1C1C1E)
    static let ink = Color(light: 0x111111, dark: 0xF5F5F2)
    static let secondaryInk = Color(light: 0x6B7280, dark: 0x9CA3AF)
    static let hairline = Color(light: 0xE5E5E0, dark: 0x262626)
    static let accent = Color(light: 0x334155, dark: 0xCBD5E1)
}

/// An RGB color parsed from a 24-bit hex value such as `0xFAFAF8`.
struct RGB: Equatable {
    let red: Double
    let green: Double
    let blue: Double

    init(hex: UInt32) {
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
    }

    var uiColor: UIColor {
        UIColor(red: red, green: green, blue: blue, alpha: 1)
    }
}

extension Color {
    /// A color that follows the system light/dark appearance.
    init(light: UInt32, dark: UInt32) {
        let lightColor = RGB(hex: light).uiColor
        let darkColor = RGB(hex: dark).uiColor
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? darkColor : lightColor
        })
    }
}
