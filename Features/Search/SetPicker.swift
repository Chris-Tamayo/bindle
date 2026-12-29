import SwiftUI

/// A set's picture for set lists (owner, 2026-12-10: sets are hard to recognize
/// from text alone). The official picture first (owner, 2026-12-15: the
/// pokemon.com logo for English sets, the pokemon-card.com booster pack for
/// Japanese ones), else the TCGdex logo, else the set's cover card (its most
/// valuable card), else the grid mark. Each falls through to the next when it
/// fails to load, so there is never a broken icon.
struct SetArtwork: View {
    let set: CardSetSummary
    var width: CGFloat = 72
    var height: CGFloat = 44

    var body: some View {
        Group {
            if let official = set.officialImageURL {
                CachedImage(url: official) { phase in
                    switch phase {
                    case .success(let image): image.resizable().scaledToFit()
                    case .failure: logo
                    default: placeholder.modifier(SkeletonShimmer())
                    }
                }
            } else {
                logo
            }
        }
        .frame(width: width, height: height)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var logo: some View {
        if let logo = set.logoURL {
            CachedImage(url: logo) { phase in
                switch phase {
                case .success(let image): image.resizable().scaledToFit()
                case .failure: cover
                default: placeholder.modifier(SkeletonShimmer())
                }
            }
        } else {
            cover
        }
    }

    @ViewBuilder private var cover: some View {
        if let url = set.coverThumbnailURL {
            CachedImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                        .frame(width: height * CardThumbnail.aspectRatio, height: height)
                        .clipShape(CardShape())
                case .failure: mark
                default: placeholder.modifier(SkeletonShimmer())
                }
            }
        } else {
            mark
        }
    }

    private var placeholder: some View {
        CardShape()
            .fill(BindleColor.hairline)
            .frame(width: height * CardThumbnail.aspectRatio, height: height)
    }

    private var mark: some View { GridMark(size: height * 0.7) }
}

/// One set in a set list: picture, name, then card count, year and symbol.
struct SetPickerRow: View {
    let set: CardSetSummary
    var isSelected = false

    var body: some View {
        HStack(spacing: BindleSpacing.sm) {
            SetArtwork(set: set)
            VStack(alignment: .leading, spacing: 2) {
                Text(set.name)
                    .font(BindleFont.body)
                    .foregroundStyle(BindleColor.ink)
                HStack(spacing: BindleSpacing.xxs) {
                    if let symbol = set.symbolURL {
                        CachedImage(url: symbol) { phase in
                            switch phase {
                            case .success(let image): image.resizable().scaledToFit().frame(width: 14, height: 14)
                            // No gap where a symbol should be when it can't load.
                            case .failure: EmptyView()
                            default: Color.clear.frame(width: 14, height: 14)
                            }
                        }
                        .accessibilityHidden(true)
                    }
                    if !set.detail.isEmpty {
                        Text(set.detail)
                            .font(BindleFont.meta)
                            .foregroundStyle(BindleColor.secondaryInk)
                    }
                }
            }
            Spacer(minLength: 0)
            if isSelected {
                Image(systemName: "checkmark")
                    .foregroundStyle(BindleColor.accent)
                    .accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// The Search set filter: every set with its picture, searchable by name.
struct SetPickerSheet: View {
    let sets: [CardSetSummary]
    let selected: CardSetSummary?
    let onPick: (CardSetSummary?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var filter = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                BindleSearchField(text: $filter, prompt: "Find a set")
                    .padding(.horizontal, BindleSpacing.pageMargin)
                    .padding(.vertical, BindleSpacing.xs)
                List {
                    Button {
                        pick(nil)
                    } label: {
                        HStack {
                            Text("All sets").font(BindleFont.body).foregroundStyle(BindleColor.ink)
                            Spacer()
                            if selected == nil {
                                Image(systemName: "checkmark").foregroundStyle(BindleColor.accent)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("setPicker.all")
                    if sets.isEmpty { SkeletonTextRows(count: 6) }
                    ForEach(filtered) { set in
                        Button { pick(set) } label: {
                            SetPickerRow(set: set, isSelected: set.id == selected?.id)
                        }
                        .accessibilityIdentifier("setPicker.set.\(set.name)")
                    }
                }
                .listStyle(.plain)
            }
            .background(BindleColor.background)
            .navigationTitle("Choose a set")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    HeaderTextButton(title: "Cancel") { dismiss() }
                }
                .plainToolbarItem()
            }
        }
    }

    private var filtered: [CardSetSummary] {
        filter.isEmpty ? sets : sets.filter { SearchNormalizer.matches(filter, in: $0.name) }
    }

    private func pick(_ set: CardSetSummary?) {
        onPick(set)
        dismiss()
    }
}
