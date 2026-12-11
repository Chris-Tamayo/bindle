import SwiftUI

/// "6 of 9 owned · 2 needed · 1 open pocket", the bar, and page value.
struct BuilderProgress: View {
    let grid: PageGrid
    @Environment(PriceStore.self) private var prices

    var body: some View {
        let progress = grid.progress
        let value = prices.value(of: grid)
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(progress.pageLabel)
                    .font(BindleFont.meta(.semibold))
                    .foregroundStyle(BindleColor.ink)
                    .accessibilityIdentifier("builder.progress")
                Spacer()
                Text(progress.remainingLabel)
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
            }
            .monospacedDigit()
            ProgressView(value: progress.fractionOfPage)
                .tint(BindleColor.accent)
                .accessibilityHidden(true)
            if value.totalLabel != nil || value.costLabel != nil {
                HStack {
                    if let total = value.totalLabel { Text("Page value \(total)") }
                    Spacer()
                    if let cost = value.costLabel {
                        Text(cost).accessibilityIdentifier("builder.cost")
                    }
                }
                .font(BindleFont.meta.monospacedDigit())
                .foregroundStyle(BindleColor.secondaryInk)
            }
            if let note = value.coverageNote {
                Text(note)
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
            }
        }
    }
}

/// Shown while rearranging pockets.
struct MoveBanner: View {
    let source: Int?
    let done: () -> Void

    var body: some View {
        HStack {
            Text(source.map { "Tap a pocket to move pocket \($0 + 1) there" } ?? "Tap a card to move it")
                .font(BindleFont.meta)
                .foregroundStyle(BindleColor.ink)
            Spacer()
            Button("Done", action: done)
                .font(BindleFont.meta(.semibold))
                .frame(minHeight: BindleMetrics.minTapTarget)
        }
        .padding(.horizontal, BindleSpacing.sm)
        .background(Rectangle().fill(BindleColor.surface))
        .overlay(Rectangle().strokeBorder(BindleColor.hairline))
    }
}

/// Starting actions on a blank page, so it never opens as an empty grid with
/// no guidance (PRD v1.4 I): search the catalog, pick from what you own, or
/// copy someone's page from Discover.
struct BlankPageStart: View {
    let pick: (PickerSource) -> Void
    @Environment(\.openTab) private var openTab

    var body: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            Text("Start this page")
                .font(BindleFont.meta(.semibold))
                .foregroundStyle(BindleColor.secondaryInk)
                .accessibilityAddTraits(.isHeader)
            action("Search cards", detail: "Add from every card, as wanted", image: "magnifyingglass", id: "blank.search") {
                pick(.search)
            }
            action("Pick from my Owned", detail: "Cards you already have, as owned", image: "checkmark.circle", id: "blank.owned") {
                pick(.owned)
            }
            action("Copy a page", detail: "Find a page in Discover and save a copy", image: "rectangle.stack", id: "blank.copy") {
                openTab(.discover)
            }
        }
        .frame(maxWidth: 520)
    }

    private func action(_ title: String, detail: String, image: String, id: String, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            HStack(spacing: BindleSpacing.sm) {
                Image(systemName: image)
                    .font(BindleIcon.row)
                    .foregroundStyle(BindleColor.accent)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.inter(.subheadline, .semibold))
                        .foregroundStyle(BindleColor.ink)
                    Text(detail)
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(BindleIcon.chevron)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .accessibilityHidden(true)
            }
            .padding(BindleSpacing.sm)
            .frame(minHeight: BindleMetrics.minTapTarget)
            .background(Rectangle().fill(BindleColor.surface))
            .overlay(Rectangle().strokeBorder(BindleColor.fieldBorder, lineWidth: BindleMetrics.hairlineWidth))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

/// Docked bar: pockets per page, rearrange, Add card.
struct BuilderBar: View {
    let layout: PageLayout
    let canAdd: Bool
    let isRearranging: Bool
    let changeLayout: (PageLayout) -> Void
    let rearrange: () -> Void
    let addCard: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            layoutPicker
            Spacer(minLength: BindleSpacing.xs)
            Button(action: rearrange) {
                Image(systemName: "arrow.up.arrow.down")
                    .font(BindleIcon.row)
                    .foregroundStyle(isRearranging ? BindleColor.background : BindleColor.ink)
                    .frame(width: 44, height: 44)
                    .background(Rectangle().fill(isRearranging ? BindleColor.ink : .clear))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Rearrange pockets")
            .accessibilityAddTraits(isRearranging ? .isSelected : [])
            Spacer(minLength: BindleSpacing.xs)
            Button(action: addCard) {
                Label("Add cards", systemImage: "plus")
                    .font(.inter(.subheadline, .semibold))
                    .fixedSize()
                    .foregroundStyle(BindleColor.onAccent)
                    .padding(.horizontal, 18)
                    .frame(height: 48)
                    .background(Rectangle().fill(BindleColor.accentFill))
                    .overlay(Rectangle().strokeBorder(BindleColor.actionBorder, lineWidth: BindleMetrics.hairlineWidth))
            }
            .buttonStyle(.plain)
            .disabled(!canAdd)
            .opacity(canAdd ? 1 : 0.5)
            .layoutPriority(1)
            .accessibilityIdentifier("builder.addCard")
        }
        .padding(.horizontal, BindleSpacing.md - 8)
        .padding(.vertical, BindleSpacing.xs)
        // Docked and opaque with a hairline on top (Squarespace's bottom bars),
        // so page content never shows through it.
        .background(BindleColor.background)
        .overlay(alignment: .top) {
            Rectangle().fill(BindleColor.hairline).frame(height: BindleMetrics.hairlineWidth)
        }
    }

    private var layoutPicker: some View {
        HStack(spacing: 2) {
            ForEach(PageLayout.allCases) { option in
                Button { changeLayout(option) } label: {
                    Text("\(option.capacity)")
                        .font(.inter(.footnote, .semibold).monospacedDigit())
                        .foregroundStyle(layout == option ? BindleColor.background : BindleColor.ink)
                        .frame(width: 40, height: 40)
                        .background(Rectangle().fill(layout == option ? BindleColor.ink : BindleColor.surface))
                        .overlay(
                            Rectangle()
                                .strokeBorder(layout == option ? BindleColor.ink : BindleColor.fieldBorder,
                                              lineWidth: BindleMetrics.hairlineWidth)
                        )
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(option.capacity) pockets per page")
                .accessibilityAddTraits(layout == option ? .isSelected : [])
                .accessibilityIdentifier("builder.layout.\(option.capacity)")
            }
        }
    }
}
