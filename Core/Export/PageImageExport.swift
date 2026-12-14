import SwiftUI
import UIKit

/// "Share page image" (PRD v1.4 D): the page drawn as a PNG for the share
/// sheet: title, binder, creator credit, the pockets with owned and wanted
/// styling, and a small MyBinder mark. Card art is the low-resolution
/// thumbnail only (v1.3 Q30: no full-resolution art leaves the app). Free.
struct ExportedPage: Sendable {
    let title: String
    let binderTitle: String?
    let creator: String?
    let grid: PageGrid
    /// The binder's page background, so the image looks like the page.
    var background: PageBackground = .standard
    /// Thumbnails by pocket; a pocket without one shows the card's name face.
    var images: [Int: UIImage] = [:]
}

enum PageImageExport {
    /// Laid out at a phone's width and drawn at 3x: 1170 pixels wide.
    static let width: CGFloat = 390
    static let scale: CGFloat = 3

    /// Loads each pocket's low-resolution thumbnail, from the cache when it's there.
    @MainActor
    static func loadImages(for grid: PageGrid, load: (URL) async -> UIImage? = { await CardImageLoader.shared.image(for: $0) })
        async -> [Int: UIImage] {
        var images: [Int: UIImage] = [:]
        for (index, slot) in grid.slots.enumerated() {
            guard let url = slot.card?.thumbnailURL, let image = await load(url) else { continue }
            images[index] = image
        }
        return images
    }

    /// The page as an image, always light and at the default text size so
    /// every export looks the same.
    @MainActor
    static func render(_ page: ExportedPage) -> UIImage? {
        let renderer = ImageRenderer(content: ExportedPageView(page: page)
            .environment(\.colorScheme, .light)
            .environment(\.dynamicTypeSize, .large))
        renderer.scale = scale
        renderer.proposedSize = ProposedViewSize(width: width, height: nil)
        return renderer.uiImage
    }

    /// The PNG in a temporary file named after the page, for the share sheet.
    @MainActor
    static func file(for page: ExportedPage) throws -> URL? {
        guard let data = render(page)?.pngData() else { return nil }
        let name = page.title.components(separatedBy: CharacterSet(charactersIn: "/\\:?*\"<>|")).joined()
            .trimmingCharacters(in: .whitespaces)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("PageImages", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent("\(name.isEmpty ? "Page" : name).png")
        try data.write(to: url, options: .atomic)
        return url
    }
}

/// What the image shows. Not interactive; drawn once by `ImageRenderer`.
struct ExportedPageView: View {
    let page: ExportedPage

    var body: some View {
        let grid = page.grid
        VStack(alignment: .leading, spacing: BindleSpacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                if let binder = page.binderTitle {
                    Text(binder.uppercased())
                        .font(BindleFont.eyebrow)
                        .tracking(0.6)
                        .foregroundStyle(BindleColor.secondaryInk)
                }
                Text(page.title)
                    .font(BindleFont.title)
                    .foregroundStyle(BindleColor.ink)
                if let creator = page.creator {
                    Text("Inspired by @\(creator)")
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                }
            }
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(0..<grid.layout.rows, id: \.self) { row in
                    GridRow {
                        ForEach(0..<grid.layout.columns, id: \.self) { column in
                            let index = row * grid.layout.columns + column
                            pocket(grid.slots[index], image: page.images[index])
                        }
                    }
                }
            }
            .padding(10)
            .pageSurface(page.background)
            .background(Rectangle().fill(page.background.fill))
            .overlay(Rectangle().strokeBorder(BindleColor.hairline))
            HStack(spacing: BindleSpacing.xs) {
                let progress = grid.progress
                Text("\(progress.owned) of \(progress.capacity) owned")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                Spacer(minLength: BindleSpacing.sm)
                GridMark(size: 14)
                Text(AppBrand.name)
                    .font(BindleFont.meta(.semibold))
                    .foregroundStyle(BindleColor.ink)
            }
        }
        .padding(BindleSpacing.md)
        .frame(width: PageImageExport.width, alignment: .leading)
        .background(BindleColor.background)
    }

    @ViewBuilder
    private func pocket(_ slot: Slot, image: UIImage?) -> some View {
        let shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        ZStack {
            shape.fill(BindleColor.background)
            if let card = slot.card {
                Group {
                    if let image {
                        Image(uiImage: image).resizable().scaledToFill()
                    } else {
                        NoPhotoCardFace(card: card, reason: .noPhoto)
                    }
                }
                .clipShape(shape)
                // Wanted: greyed out a little, as in the app.
                .grayscale(slot.state == .wanted ? 0.6 : 0)
                .opacity(slot.state == .wanted ? 0.6 : 1)
            } else {
                shape.strokeBorder(BindleColor.secondaryInk.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
        }
        .aspectRatio(CardThumbnail.aspectRatio, contentMode: .fit)
    }
}
