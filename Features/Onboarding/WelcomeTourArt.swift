import SwiftUI

/// The cards and pages the welcome tour shows. Written here, not loaded from
/// the catalog, so the first launch needs only the pictures.
enum WelcomeTourSample {
    /// "Under the sea", one of MyBinder's own pages (Backend/catalog/starter-pages).
    static let underTheSea = [
        card("Vaporeon VMAX", "SWSH Black Star Promos", "SWSH182", "swsh/swshp/SWSH182"),
        card("Marill", "Paldea Evolved", "204", "sv/sv02/204"),
        CardRef(id: "tour-lapras", name: "Lapras", setName: "VSTAR Universe", number: "177", language: .ja,
                imageBase: "https://tcgplayer-cdn.tcgplayer.com/product/571715"),
        card("Phione", "Twilight Masquerade", "175", "sv/sv06/175"),
        card("Wartortle", "151", "171", "sv/sv03.5/171"),
        card("Wattrel", "Twilight Masquerade", "178", "sv/sv06/178"),
        card("Clauncher", "Scarlet & Violet", "205", "sv/sv01/205"),
        card("Mantyke", "Paradox Rift", "189", "sv/sv04/189"),
        card("Horsea", "Shrouded Fable", "067", "sv/sv06.5/067"),
    ]

    /// A page of the 151 set, some cards still missing.
    static let masterSet: PageGrid = {
        let names = [
            "001": "Bulbasaur", "002": "Ivysaur", "003": "Venusaur ex", "004": "Charmander", "005": "Charmeleon",
            "006": "Charizard ex", "007": "Squirtle", "008": "Wartortle", "009": "Blastoise ex",
        ]
        let missing: Set = ["003", "005", "009"]
        return PageGrid(layout: .pocket9, slots: names.sorted { $0.key < $1.key }.map { number, name in
            Slot(card: card(name, "151", number, "sv/sv03.5/\(number)"), state: missing.contains(number) ? .wanted : .owned)
        })
    }()

    struct PublicPage: Identifiable {
        let title: String
        let grid: PageGrid
        var id: String { title }
    }

    /// Four of MyBinder's own pages, laid out like Discover.
    static let publicPages = [
        page("Paldea starters", .pocket9, [
            ("Sprigatito", "196"), ("Floragato", "197"), ("Meowscarada ex", "256"),
            ("Fuecoco", "201"), ("Crocalor", "202"), ("Skeledirge ex", "258"),
            ("Quaxly", "206"), ("Quaxwell", "207"), ("Quaquaval ex", "260"),
        ].map { card($0.0, "Paldea Evolved", $0.1, "sv/sv02/\($0.1)") }),
        page("Bulbasaur garden", .pocket4, [
            card("Bulbasaur", "151", "166", "sv/sv03.5/166"),
            card("Ivysaur", "151", "167", "sv/sv03.5/167"),
            card("Venusaur ex", "151", "198", "sv/sv03.5/198"),
            card("Gardenia's Vigor", "Crown Zenith Galarian Gallery", "GG61", "swsh/swsh12.5/GG61"),
        ]),
        page("Eevee and friends", .pocket4, [
            ("Leafeon ex", "144"), ("Sylveon ex", "156"), ("Umbreon ex", "161"), ("Eevee ex", "167"),
        ].map { card($0.0, "Prismatic Evolutions", $0.1, "sv/sv08.5/\($0.1)") }),
        page("Under the sea", .pocket9, underTheSea),
    ]

    /// Every picture in the tour, so later screens open with their art ready.
    static var imageURLs: [URL] {
        (underTheSea + masterSet.cards + publicPages.flatMap(\.grid.cards)).compactMap(\.thumbnailURL)
    }

    private static func card(_ name: String, _ set: String, _ number: String, _ path: String) -> CardRef {
        CardRef(id: "tour-\(path)", name: name, setName: set, number: number, language: .en,
                imageBase: "https://assets.tcgdex.net/en/\(path)")
    }

    private static func page(_ title: String, _ layout: PageLayout, _ cards: [CardRef]) -> PublicPage {
        PublicPage(title: title, grid: PageGrid(layout: layout, slots: cards.map { Slot(card: $0, state: .owned) }))
    }
}

/// Sizes for the tour's art, which fills whatever height the text leaves.
enum WelcomeTourLayout {
    /// The widest card that lets the whole grid fit in `size`.
    static func cardWidth(in size: CGSize, columns: Int, rows: Int, gap: CGFloat) -> CGFloat {
        let byWidth = (size.width - gap * CGFloat(columns - 1)) / CGFloat(columns)
        let byHeight = (size.height - gap * CGFloat(rows - 1)) / CGFloat(rows) * CardThumbnail.aspectRatio
        return max(0, min(byWidth, byHeight))
    }
}

/// Screen 1: a page with one open pocket, and its last card dropping in once.
struct DesignPageArt: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPlaced = false

    private static let gap = BindleSpacing.xs
    private static let padding = BindleSpacing.row

    var body: some View {
        GeometryReader { space in
            // As wide as the text, with room under the page for the loose card,
            // which leans out into the page margin.
            let room = CGSize(width: space.size.width - Self.padding * 2,
                              height: space.size.height * 0.9 - Self.padding * 2)
            let width = WelcomeTourLayout.cardWidth(in: room, columns: 3, rows: 3, gap: Self.gap)
            let height = width / CardThumbnail.aspectRatio
            page(cardWidth: width)
                .overlay(alignment: .bottomTrailing) {
                    CardThumbnail(card: WelcomeTourSample.underTheSea.last)
                        .frame(width: width, height: height)
                        .rotationEffect(.degrees(isPlaced ? 0 : 7))
                        .offset(x: isPlaced ? 0 : width * 0.2, y: isPlaced ? 0 : height * 0.3)
                        .padding(Self.padding)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel("Example: a binder page of nine water cards")
        .task {
            if reduceMotion { return isPlaced = true }
            // Wait for the art, so a first launch doesn't drop a blank card.
            await ImagePrefetcher.prefetch(WelcomeTourSample.underTheSea.compactMap(\.thumbnailURL))
            try? await Task.sleep(for: .seconds(0.9))
            drop()
        }
        .task {
            // On a slow or missing connection, drop it anyway.
            try? await Task.sleep(for: .seconds(4))
            drop()
        }
    }

    private func drop() {
        guard !Task.isCancelled, !isPlaced else { return }
        withAnimation(.easeInOut(duration: 0.6)) { isPlaced = true }
    }

    private func page(cardWidth: CGFloat) -> some View {
        let cards = WelcomeTourSample.underTheSea
        return Grid(horizontalSpacing: Self.gap, verticalSpacing: Self.gap) {
            ForEach(0..<3, id: \.self) { row in
                GridRow {
                    ForEach(0..<3, id: \.self) { column in
                        let index = row * 3 + column
                        Group {
                            if index < cards.count - 1 { CardThumbnail(card: cards[index]) } else { openPocket }
                        }
                        .frame(width: cardWidth, height: cardWidth / CardThumbnail.aspectRatio)
                    }
                }
            }
        }
        .padding(Self.padding)
        .pageSurface(.black)
        .background(PageBackground.black.fill)
    }

    private var openPocket: some View {
        CardShape().strokeBorder(
            BindleColor.fieldBorder, style: StrokeStyle(lineWidth: BindleMetrics.hairlineWidth, dash: [4, 3])
        )
    }
}

/// Screen 2: part of a master set, with progress and the missing cards greyed out.
struct MasterSetArt: View {
    private let grid = WelcomeTourSample.masterSet
    private static let gap = BindleSpacing.xs
    private static let headerHeight: CGFloat = 32

    var body: some View {
        GeometryReader { space in
            let columns = grid.layout.columns
            let room = CGSize(width: space.size.width, height: space.size.height - Self.headerHeight - BindleSpacing.sm)
            let width = WelcomeTourLayout.cardWidth(in: room, columns: columns, rows: grid.layout.rows, gap: Self.gap)
            VStack(spacing: BindleSpacing.sm) {
                header.frame(height: Self.headerHeight)
                Grid(horizontalSpacing: Self.gap, verticalSpacing: Self.gap) {
                    ForEach(0..<grid.layout.rows, id: \.self) { row in
                        GridRow {
                            ForEach(0..<columns, id: \.self) { column in
                                let index = row * columns + column
                                SlotView(slot: grid.slots[index], position: index, isCompact: true)
                                    .frame(width: width, height: width / CardThumbnail.aspectRatio)
                            }
                        }
                    }
                }
            }
            // The progress bar is as wide as the cards.
            .frame(width: width * CGFloat(columns) + Self.gap * CGFloat(columns - 1))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .environment(\.isDesignView, false)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel("Example: the 151 set, \(grid.progress.pageLabel)")
    }

    private var header: some View {
        VStack(spacing: BindleSpacing.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text("151").font(BindleFont.sectionTitle).foregroundStyle(BindleColor.ink)
                Spacer()
                Text(grid.progress.pageLabel)
                    .font(BindleFont.meta.monospacedDigit())
                    .foregroundStyle(BindleColor.secondaryInk)
            }
            GeometryReader { space in
                ZStack(alignment: .leading) {
                    Rectangle().fill(BindleColor.hairline)
                    Rectangle().fill(BindleColor.ink)
                        .frame(width: space.size.width * grid.progress.fractionOwned)
                }
            }
            .frame(height: BindleSpacing.xxs)
        }
    }
}

/// Screen 3: four pages in two columns like Discover, with only their titles (Chris, 2026-12-23).
struct DiscoverPagesArt: View {
    private static let captionHeight: CGFloat = 24

    var body: some View {
        GeometryReader { space in
            let pages = WelcomeTourSample.publicPages
            let previewHeight = Self.previewHeight(in: space.size)
            Grid(alignment: .leading, horizontalSpacing: BindleSpacing.row, verticalSpacing: BindleSpacing.row) {
                ForEach(0..<2, id: \.self) { row in
                    GridRow {
                        ForEach(pages[(row * 2)..<(row * 2 + 2)]) { tile($0, height: previewHeight) }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel("Example pages: " + WelcomeTourSample.publicPages.map(\.title).joined(separator: ", "))
    }

    private func tile(_ page: WelcomeTourSample.PublicPage, height: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
            PagePreview(grid: page.grid)
                .environment(\.isDesignView, true)
                .frame(width: page.grid.layout.previewWidth(forHeight: height), height: height)
            Text(page.title)
                .font(BindleFont.meta(.semibold))
                .foregroundStyle(BindleColor.ink)
                .lineLimit(1)
                .frame(height: Self.captionHeight - BindleSpacing.xxs, alignment: .top)
        }
    }

    /// As tall as two rows and their captions allow, or as wide as two columns do.
    static func previewHeight(in size: CGSize) -> CGFloat {
        let byHeight = (size.height - BindleSpacing.row) / 2 - captionHeight
        let widthPerPoint = PageLayout.pocket9.previewWidth(forHeight: 1000) / 1000
        let byWidth = (size.width - BindleSpacing.row) / 2 / widthPerPoint
        return max(0, min(byHeight, byWidth))
    }
}
