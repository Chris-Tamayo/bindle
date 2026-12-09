import SwiftUI

/// SF Pro only, Dynamic Type everywhere (PRD: Typography).
enum BindleFont {
    /// Binder and page names.
    static let largeTitle = Font.largeTitle.weight(.semibold)
    /// Section headers.
    static let title = Font.title3.weight(.semibold)
    /// Body copy, 15pt at the default content size.
    static let body = Font.system(.subheadline)
    /// Metadata and prices, 13pt at the default content size. Pair with `secondaryInk`.
    static let meta = Font.system(.footnote)
    /// Prices: right-aligned, tabular numbers.
    static let price = Font.system(.footnote).monospacedDigit()
}
