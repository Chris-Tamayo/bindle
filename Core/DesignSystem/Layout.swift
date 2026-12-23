import CoreGraphics

/// 4pt spacing grid and shape tokens (PRD: Shape and spacing; DESIGN.md).
enum BindleSpacing {
    /// Between a title and its meta line, the one off-grid value.
    static let tight: CGFloat = 2
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    /// Gaps inside a row: icon to text, thumbnail to title.
    static let row: CGFloat = 12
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
    /// Page previews side by side in a row: one height for every page size.
    static let pagePreviewHeight: CGFloat = 148
}

extension PageLayout {
    /// The gap between pockets in a `PagePreview`.
    static let previewGap: CGFloat = 2

    /// How wide a `PagePreview` is at a given height, so pages of different
    /// sizes can share one height.
    func previewWidth(forHeight height: CGFloat) -> CGFloat {
        let pocketHeight = (height - Self.previewGap * CGFloat(rows - 1)) / CGFloat(rows)
        return pocketHeight * CardThumbnail.aspectRatio * CGFloat(columns) + Self.previewGap * CGFloat(columns - 1)
    }
}
