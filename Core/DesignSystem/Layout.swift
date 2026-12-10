import CoreGraphics

/// 8pt spacing grid and shape tokens (PRD: Shape and spacing).
enum BindleSpacing {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let sm: CGFloat = 16
    static let md: CGFloat = 24
    static let lg: CGFloat = 32
    static let xl: CGFloat = 48
    /// Generous page margins so the binder grid breathes.
    static let pageMargin: CGFloat = 24
}

enum BindleRadius {
    /// Card thumbnails: 10-12pt.
    static let card: CGFloat = 11
    /// Binder pockets.
    static let slot: CGFloat = 8
}

enum BindleMetrics {
    /// Minimum tap target.
    static let minTapTarget: CGFloat = 44
    /// Borders and dividers are 1pt hairlines, not shadows.
    static let hairlineWidth: CGFloat = 1
    /// Search and text fields, and primary buttons.
    static let fieldHeight: CGFloat = 48
}
