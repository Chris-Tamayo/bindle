import SwiftUI

/// "Edit binder": everything about a binder in one place (owner, 2026-12-23):
/// its name, page size and page background (PRD v1.4 M).
/// Nothing changes until Done; Cancel leaves the binder as it was. With
/// changes made, swiping down does nothing, so they aren't lost by accident.
struct EditBinderSheet: View {
    /// What the sheet shows, kept apart from the binder until Done.
    private struct Draft: Equatable {
        var name: String
        var layout: PageLayout
        var background: PageBackground
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    let binder: Binder
    /// As the sheet opened. State, so a sync meanwhile can't pass for an edit.
    @State private var original: Draft
    @State private var draft: Draft
    @State private var confirmingSize: PageLayout?
    @State private var stuckPages: [String] = []
    @FocusState private var nameFocused: Bool

    init(binder: Binder) {
        self.binder = binder
        let draft = Draft(name: binder.title, layout: binder.pageLayout, background: binder.pageBackground)
        _original = State(initialValue: draft)
        _draft = State(initialValue: draft)
    }

    private var isNameBlank: Bool { draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: BindleSpacing.lg) {
                    nameField
                    preview
                    section("Pockets per page", note: pageSizeNote) {
                        OptionBoxes(options: PageLayout.allCases,
                                    selection: $draft.layout,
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
            .scrollDismissesKeyboard(.interactively)
            .background(BindleColor.background)
            .navigationTitle("Edit binder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    HeaderTextButton(title: "Cancel") { dismiss() }
                        .accessibilityIdentifier("editBinder.cancel")
                }
                .plainToolbarItem()
                ToolbarItem(placement: .confirmationAction) {
                    HeaderTextButton(title: "Done", weight: .semibold) { done() }
                        .disabled(isNameBlank)
                        .accessibilityIdentifier("editBinder.done")
                }
                .plainToolbarItem()
            }
        }
        .presentationDetents([.large])
        .interactiveDismissDisabled(draft != original)
        .confirmSheet(item: $confirmingSize) { layout in
            ConfirmPrompt(
                title: "Switch to \(layout.title) pages?",
                message: sizeWarning(layout),
                actions: [ConfirmAction("Switch to \(layout.title)") { save() }]
            )
        }
        .confirmSheet(isPresented: Binding(get: { !stuckPages.isEmpty }, set: { if !$0 { stuckPages = [] } })) {
            .notice(
                "Some pages kept their size",
                message: "\(ListFormatter.localizedString(byJoining: stuckPages)): the binder's card bank is too full "
                    + "for the cards that wouldn't fit. Remove some bank cards, then try again."
            )
        }
        .onChange(of: stuckPages) { _, stuck in if stuck.isEmpty { dismiss() } }
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            Text("Name")
                .font(BindleFont.body(.semibold))
                .foregroundStyle(BindleColor.ink)
                .accessibilityAddTraits(.isHeader)
            TextField("Binder name", text: $draft.name)
                .font(BindleFont.body)
                .padding(.horizontal, BindleSpacing.row)
                .frame(minHeight: BindleMetrics.fieldHeight)
                .background(Rectangle().fill(BindleColor.surface))
                .overlay(Rectangle().strokeBorder(BindleColor.fieldBorder, lineWidth: BindleMetrics.hairlineWidth))
                .focused($nameFocused)
                .submitLabel(.done)
                .onSubmit { nameFocused = false }
                .accessibilityIdentifier("editBinder.name")
        }
    }

    private var pageSizeNote: String {
        let layout = draft.layout
        return "\(layout.columns) across, \(layout.rows) down, on every page in this binder."
    }

    /// Asks first when a smaller page size would move cards to the card bank.
    private func done() {
        nameFocused = false
        if draft.layout != original.layout,
           BinderStore(context: context).cardsToBank(binder, resizingTo: draft.layout) > 0 {
            confirmingSize = draft.layout
        } else {
            save()
        }
    }

    /// Saves only what changed, then closes. A page whose card bank is too
    /// full keeps its old size, and we say which before closing.
    private func save() {
        guard binder.stillExists else { return dismiss() }
        let store = BinderStore(context: context)
        if draft.name != original.name { store.rename(binder, to: draft.name) }
        if draft.background != original.background { store.setPageBackground(draft.background, for: binder) }
        let stuck = draft.layout == original.layout ? [] : store.setPageLayout(draft.layout, for: binder)
        if stuck.isEmpty { dismiss() } else { stuckPages = stuck.map(\.title) }
    }

    private func sizeWarning(_ layout: PageLayout) -> String {
        let count = BinderStore(context: context).cardsToBank(binder, resizingTo: layout)
        return "\(count) card\(count == 1 ? "" : "s") won't fit on \(layout.title) pages "
            + "and will move to this binder's card bank."
    }

    private var preview: some View {
        var grid = binder.orderedPages.first?.grid ?? PageGrid(layout: draft.layout)
        grid.changeLayout(to: draft.layout)
        return PagePreview(grid: grid, background: draft.background)
            .frame(width: 120)
            .padding(3)
            .frame(height: 170, alignment: .top)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Preview, page background: \(draft.background.title)")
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

    private func backgroundChoice(_ background: PageBackground) -> some View {
        let isSelected = draft.background == background
        return Button {
            draft.background = background
        } label: {
            HStack(spacing: BindleSpacing.sm) {
                Rectangle()
                    .fill(background.fill)
                    .frame(width: 28, height: 28)
                    .overlay(Rectangle().strokeBorder(BindleColor.fieldBorder, lineWidth: 1))
                Text(background.title)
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
        .accessibilityLabel(background == .standard ? background.title : "\(background.title) pages")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("style.page.\(background.rawValue)")
    }
}
