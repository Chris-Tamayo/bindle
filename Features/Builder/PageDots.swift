import SwiftUI

/// Page position in the binder: dots, the current one stretched, "+N" past 5.
struct PageDots: View {
    let count: Int
    let selected: Int
    let select: (Int) -> Void

    private static let maxDots = 5

    var body: some View {
        let window = visibleRange
        HStack(spacing: 6) {
            ForEach(Array(window), id: \.self) { index in
                Button { select(index) } label: {
                    Capsule()
                        .fill(index == selected ? BindleColor.ink : BindleColor.hairline)
                        .frame(width: index == selected ? 18 : 6, height: 6)
                        .frame(minWidth: 18, minHeight: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHidden(true)
            }
            if count > window.upperBound {
                Text("+\(count - window.upperBound)")
                    .font(.inter(.caption))
                    .foregroundStyle(BindleColor.secondaryInk)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Page \(selected + 1) of \(count)")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment where selected + 1 < count: select(selected + 1)
            case .decrement where selected > 0: select(selected - 1)
            default: break
            }
        }
        .accessibilityIdentifier("builder.pageDots")
    }

    /// Up to five dots around the current page.
    private var visibleRange: Range<Int> {
        guard count > Self.maxDots else { return 0..<count }
        let start = min(max(0, selected - 2), count - Self.maxDots)
        return start..<(start + Self.maxDots)
    }
}

/// The builder's two-line title, as in the mock: the binder's name over
/// "Page 3 of 12". A page the user renamed keeps its name in the second line.
struct BuilderTitle: Equatable {
    let title: String
    let subtitle: String?

    init(binderTitle: String?, pageTitle: String, index: Int, count: Int) {
        let position = count > 1 ? "Page \(index + 1) of \(count)" : nil
        guard let binderTitle, !binderTitle.isEmpty else {
            title = pageTitle
            subtitle = position
            return
        }
        title = binderTitle
        if Self.isDefaultTitle(pageTitle) {
            subtitle = position
        } else {
            subtitle = count > 1 ? "\(pageTitle) · \(index + 1) of \(count)" : pageTitle
        }
    }

    /// "Page 2" and the like, which new pages get automatically.
    static func isDefaultTitle(_ title: String) -> Bool {
        guard title.hasPrefix("Page ") else { return false }
        let number = title.dropFirst(5)
        return !number.isEmpty && number.allSatisfy(\.isNumber)
    }
}
