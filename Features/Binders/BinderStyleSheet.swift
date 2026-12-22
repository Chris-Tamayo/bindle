import SwiftUI

/// "Binder style": the cover colour and the background of the binder's pages
/// (PRD v1.4 M), and its page size. Changes apply as you tap, like the
/// design view's eye. Free.
struct BinderStyleSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Bindable var binder: Binder
    @State private var confirmingSize: PageLayout?
    @State private var stuckPages: [String] = []

    private let swatchColumns = [GridItem(.adaptive(minimum: 76), spacing: BindleSpacing.sm)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: BindleSpacing.lg) {
                    preview
                    section("Cover colour", note: "Shows on the Binders screen and at the top of this binder.") {
                        LazyVGrid(columns: swatchColumns, alignment: .leading, spacing: BindleSpacing.sm) {
                            coverChoice(nil)
                            ForEach(BinderCover.allCases) { coverChoice($0) }
                        }
                    }
                    section("Pockets per page", note: pageSizeNote) {
                        OptionBoxes(options: PageLayout.allCases,
                                    selection: Binding(get: { binder.pageLayout }, set: { requestSize($0) }),
                                    title: { "\($0.capacity)" }, identifier: "style.size")
                    }
                    section("Page background", note: "For every page in this binder. Wanted cards stay greyed out on each.") {
                        VStack(spacing: BindleSpacing.xs) {
                            ForEach(PageBackground.allCases) { backgroundChoice($0) }
                        }
                    }
                }
                .padding(BindleSpacing.pageMargin)
            }
            .background(BindleColor.background)
            .navigationTitle("Binder style")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    HeaderTextButton(title: "Done", weight: .semibold) { dismiss() }
                        .accessibilityIdentifier("style.done")
                }
                .plainToolbarItem()
            }
        }
        .presentationDetents([.large])
        .confirmationDialog(
            confirmingSize.map(sizeWarning) ?? "",
            isPresented: Binding(get: { confirmingSize != nil }, set: { if !$0 { confirmingSize = nil } }),
            titleVisibility: .visible,
            presenting: confirmingSize
        ) { layout in
            Button("Switch to \(layout.title)") { applySize(layout) }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Some pages kept their size",
               isPresented: Binding(get: { !stuckPages.isEmpty }, set: { if !$0 { stuckPages = [] } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("\(ListFormatter.localizedString(byJoining: stuckPages)): the binder's card bank is too full "
                 + "for the cards that wouldn't fit. Remove some bank cards, then try again.")
        }
    }

    private var pageSizeNote: String {
        let layout = binder.pageLayout
        return "\(layout.columns) across, \(layout.rows) down, on every page in this binder."
    }

    private func requestSize(_ layout: PageLayout) {
        guard layout != binder.pageLayout else { return }
        if BinderStore(context: context).cardsToBank(binder, resizingTo: layout) > 0 {
            confirmingSize = layout
        } else {
            applySize(layout)
        }
    }

    /// A page whose card bank is too full keeps its old size, and we say which.
    private func applySize(_ layout: PageLayout) {
        stuckPages = BinderStore(context: context).setPageLayout(layout, for: binder).map(\.title)
    }

    private func sizeWarning(_ layout: PageLayout) -> String {
        let count = BinderStore(context: context).cardsToBank(binder, resizingTo: layout)
        return "\(count) card\(count == 1 ? "" : "s") won't fit on \(layout.title) pages "
            + "and will move to this binder's card bank."
    }

    private var preview: some View {
        HStack(alignment: .top, spacing: BindleSpacing.sm) {
            CoverAccent(cover: binder.cover, axis: .vertical, thickness: 6)
            PagePreview(grid: binder.orderedPages.first?.grid ?? PageGrid(layout: binder.defaultLayout),
                        background: binder.pageBackground)
                .frame(width: 120)
                .padding(3)
        }
        .frame(height: 170, alignment: .top)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview: \(binder.cover?.title ?? "no") cover, \(binder.pageBackground.title.lowercased()) pages")
        .accessibilityIdentifier("style.preview")
    }

    private func section(_ title: String, note: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            Text(title)
                .font(BindleFont.body(.semibold))
                .foregroundStyle(BindleColor.ink)
                .accessibilityAddTraits(.isHeader)
            Text(note)
                .font(BindleFont.meta)
                .foregroundStyle(BindleColor.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            content()
                .padding(.top, BindleSpacing.xxs)
        }
    }

    private func coverChoice(_ cover: BinderCover?) -> some View {
        let isSelected = binder.cover == cover
        return Button {
            binder.cover = cover
            binder.touch()
        } label: {
            VStack(spacing: BindleSpacing.xxs) {
                ZStack {
                    if let cover {
                        Rectangle().fill(cover.color)
                    } else {
                        Image(systemName: "nosign").foregroundStyle(BindleColor.secondaryInk)
                    }
                }
                .frame(width: 44, height: 44)
                .overlay(Rectangle().strokeBorder(BindleColor.fieldBorder, lineWidth: 1))
                .padding(3)
                .overlay(Rectangle().strokeBorder(isSelected ? BindleColor.ink : .clear, lineWidth: 2))
                Text(cover?.title ?? "None")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(cover.map { "\($0.title) cover" } ?? "No cover colour")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("style.cover.\(cover?.rawValue ?? "none")")
    }

    private func backgroundChoice(_ background: PageBackground) -> some View {
        let isSelected = binder.pageBackground == background
        return Button {
            binder.pageBackground = background
            binder.touch()
        } label: {
            HStack(spacing: BindleSpacing.sm) {
                Rectangle()
                    .fill(background.fill)
                    .frame(width: 28, height: 28)
                    .overlay(Rectangle().strokeBorder(BindleColor.fieldBorder, lineWidth: 1))
                Text(background == .standard ? "Default (follows light and dark mode)" : background.title)
                    .font(BindleFont.body)
                    .foregroundStyle(BindleColor.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: BindleSpacing.xs)
                if isSelected {
                    Image(systemName: "checkmark").foregroundStyle(BindleColor.ink)
                }
            }
            .padding(.horizontal, BindleSpacing.sm)
            .frame(minHeight: BindleMetrics.minTapTarget)
            .overlay(Rectangle().strokeBorder(isSelected ? BindleColor.ink : BindleColor.fieldBorder, lineWidth: isSelected ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(background.title) pages")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("style.page.\(background.rawValue)")
    }
}
