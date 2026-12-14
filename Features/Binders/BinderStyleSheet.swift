import SwiftUI

/// "Binder style": the cover colour and the background of the binder's pages
/// (PRD v1.4 M). Changes apply as you tap, like the design view's eye. Free.
struct BinderStyleSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var binder: Binder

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
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("style.done")
                }
            }
        }
        .presentationDetents([.large])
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
