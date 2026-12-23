import SwiftUI

/// What a Discover search asks for: pages with a Pokémon, a creator by
/// username, or both. "@name" looks up only the creator.
struct DiscoverQuery: Equatable {
    let species: String
    let creatorUsername: String?
    /// Starts with "@", so no pages are searched.
    let isCreatorOnly: Bool

    init(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        isCreatorOnly = trimmed.hasPrefix("@")
        if isCreatorOnly {
            species = ""
            creatorUsername = Self.username(String(trimmed.dropFirst()))
        } else {
            species = trimmed
            creatorUsername = Self.username(trimmed)
        }
    }

    private static func username(_ text: String) -> String? {
        UsernameRules.problem(with: text) == nil ? UsernameRules.normalized(text) : nil
    }
}

/// Discover's chips: the sort, EN / JP, page size, and the viewer's own cards
/// highlighted. Sort, Size and My cards open a sheet from the bottom edge.
struct BrowseBar: View {
    @Bindable var model: BrowseModel
    @AppStorage(PublicPageLook.storageKey) private var highlightsOwned = false
    @State private var isSorting = false
    @State private var isSizing = false
    @State private var isHighlighting = false

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: BindleSpacing.xs) {
                Button { isSorting = true } label: {
                    Label(model.sort.title, systemImage: "arrow.up.arrow.down")
                }
                .buttonStyle(PillButtonStyle(kind: .secondary, compact: true))
                .fixedSize()
                .accessibilityLabel("Sort: \(model.sort.longTitle)")
                .accessibilityIdentifier("discover.sort")
                .confirmSheet(isPresented: $isSorting) { sortPrompt }

                chip("EN", isOn: model.language == .en) { model.language = model.language == .en ? nil : .en }
                chip("JP", isOn: model.language == .ja) { model.language = model.language == .ja ? nil : .ja }
                chip(model.layout?.title ?? "Size", isOn: model.layout != nil) { isSizing = true }
                    .accessibilityIdentifier("discover.size")
                    .confirmSheet(isPresented: $isSizing) { sizePrompt }
                chip("My cards", isOn: highlightsOwned) { isHighlighting = true }
                    .accessibilityHint("Highlight cards I own")
                    .accessibilityIdentifier("discover.myCards")
                    .highlightOwnedSheet(isPresented: $isHighlighting)
            }
            .padding(.horizontal, BindleSpacing.pageMargin)
            .padding(.vertical, BindleSpacing.xs)
        }
    }

    private var sortPrompt: ConfirmPrompt {
        ConfirmPrompt(
            title: "Sort pages by",
            actions: BrowseSort.allCases.map { sort in
                ConfirmAction(sort.longTitle, isSelected: sort == model.sort) { model.sort = sort }
            },
            style: .list
        )
    }

    private var sizePrompt: ConfirmPrompt {
        ConfirmPrompt(
            title: "Page size",
            actions: [ConfirmAction("Any size", isSelected: model.layout == nil) { model.layout = nil }]
                + PageLayout.allCases.map { layout in
                    ConfirmAction(layout.title, isSelected: layout == model.layout) { model.layout = layout }
                },
            style: .list
        )
    }

    private func chip(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .buttonStyle(PillButtonStyle(kind: isOn ? .selected : .secondary, compact: true))
            // Full label in the scrolling row, never clipped.
            .fixedSize()
            .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// A creator found by name, above the pages.
struct CreatorMatchRow: View {
    let creator: CreatorProfile

    /// "77 pages · 1 save"
    private var totals: String {
        let pages = "\(creator.pageCount) page\(creator.pageCount == 1 ? "" : "s")"
        let saves = "\(creator.savesReceived) save\(creator.savesReceived == 1 ? "" : "s")"
        return "\(pages) · \(saves)"
    }

    var body: some View {
        NavigationLink(value: CreatorRoute(username: creator.username)) {
            HStack(spacing: BindleSpacing.xs) {
                if creator.isOfficial {
                    PicksBadge(size: .row)
                } else {
                    Image(systemName: "person.crop.circle")
                        .font(BindleIcon.large)
                        .foregroundStyle(BindleColor.secondaryInk)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("@\(creator.username)")
                        .font(BindleFont.body(.semibold))
                        .foregroundStyle(BindleColor.ink)
                    Text(totals)
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(BindleIcon.chevron)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, BindleSpacing.pageMargin)
            .padding(.vertical, BindleSpacing.xs)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("discover.creator.\(creator.username)")
    }
}
