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

/// Shown on a blank page (PRD v1.4 I): cards come from + on a pocket, so the
/// one action here is copying a page (Chris, 2026-12-23).
struct BlankPageStart: View {
    let copy: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            Text("Tap + on a pocket to add cards, or start from a page you like.")
                .font(BindleFont.meta)
                .foregroundStyle(BindleColor.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: copy) {
                HStack(spacing: BindleSpacing.sm) {
                    Image(systemName: "rectangle.stack")
                        .font(BindleIcon.row)
                        .foregroundStyle(BindleColor.accent)
                        .frame(width: 28)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Copy a page")
                            .font(.inter(.subheadline, .semibold))
                            .foregroundStyle(BindleColor.ink)
                        Text("From your pages, Saved or Discover")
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
            .accessibilityIdentifier("blank.copy")
        }
        .frame(maxWidth: 520)
    }
}

/// Docked bar: Add cards. Page size is the binder's setting (or, for a
/// standalone page, in the page's menu), so it isn't here (owner, 2026-12-15).
struct BuilderBar: View {
    let canAdd: Bool
    let addCard: () -> Void

    var body: some View {
        HStack(spacing: 0) {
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
}
