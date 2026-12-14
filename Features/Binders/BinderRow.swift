import SwiftUI

struct BinderRow: View {
    let binder: Binder
    var isReadOnly = false
    /// Matching cards while searching, e.g. "Charizard, Charizard ex".
    var matchSummary: String?

    var body: some View {
        HStack(spacing: BindleSpacing.sm) {
            if let first = binder.orderedPages.first {
                PagePreview(grid: first.grid, background: binder.pageBackground).frame(width: 56)
                    .overlay(alignment: .leading) { CoverAccent(cover: binder.cover, axis: .vertical).offset(x: -8) }
            } else {
                GridMark(size: 44).frame(width: 56)
                    .overlay(alignment: .leading) { CoverAccent(cover: binder.cover, axis: .vertical).offset(x: -8) }
            }
            VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
                Text(binder.title)
                    .font(BindleFont.body(.semibold))
                    .foregroundStyle(BindleColor.ink)
                Text("\(binder.pages.count) page\(binder.pages.count == 1 ? "" : "s") · \(binder.progress.label)"
                     + (isReadOnly ? " · Read-only" : ""))
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                if let matchSummary {
                    // An HStack, not a Label: in a List row a Label reserves a wide icon column.
                    HStack(spacing: BindleSpacing.xxs) {
                        Image(systemName: "magnifyingglass")
                            .imageScale(.small)
                            .foregroundStyle(BindleColor.secondaryInk)
                        Text(matchSummary)
                            .foregroundStyle(BindleColor.ink)
                    }
                    .font(BindleFont.meta)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Has \(matchSummary)")
                }
            }
        }
        .padding(.vertical, BindleSpacing.xxs)
    }
}
