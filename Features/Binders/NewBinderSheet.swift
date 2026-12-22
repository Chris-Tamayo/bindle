import SwiftUI

/// A blank binder: its name and its page size, chosen once here and
/// changeable later in Binder settings (owner, 2026-12-15).
struct NewBinderSheet: View {
    var heading = "New binder"
    var namePrompt = "Binder name"
    var note = "Every page in this binder uses this size. You can change it later in the binder's settings."
    let create: (String, PageLayout) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var layout: PageLayout = .default
    @FocusState private var nameFocused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: BindleSpacing.md) {
                    TextField(namePrompt, text: $title)
                        .font(BindleFont.body)
                        .padding(.horizontal, BindleSpacing.row)
                        .frame(minHeight: BindleMetrics.fieldHeight)
                        .background(Rectangle().fill(BindleColor.surface))
                        .overlay(Rectangle().strokeBorder(BindleColor.fieldBorder, lineWidth: BindleMetrics.hairlineWidth))
                        .focused($nameFocused)
                        .submitLabel(.done)
                        .onSubmit { nameFocused = false }
                        .accessibilityIdentifier("newBinder.title")
                    VStack(alignment: .leading, spacing: BindleSpacing.xs) {
                        Text("Pockets per page")
                            .font(BindleFont.body(.semibold))
                            .foregroundStyle(BindleColor.ink)
                            .accessibilityAddTraits(.isHeader)
                        OptionBoxes(options: PageLayout.allCases, selection: $layout,
                                    title: { "\($0.capacity)" }, identifier: "newBinder.size")
                        Text("\(layout.columns) across, \(layout.rows) down. \(note)")
                            .font(BindleFont.meta)
                            .foregroundStyle(BindleColor.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(BindleSpacing.pageMargin)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(BindleColor.background)
            .navigationTitle(heading)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    HeaderTextButton(title: "Cancel") { dismiss() }
                }
                .plainToolbarItem()
                ToolbarItem(placement: .confirmationAction) {
                    HeaderTextButton(title: "Create", weight: .semibold) {
                        create(title, layout)
                        dismiss()
                    }
                    .accessibilityIdentifier("newBinder.create")
                }
                .plainToolbarItem()
            }
        }
        .presentationDetents([.large])
    }
}

/// A standalone page (Pages tab): its name and size. Pages in a binder take
/// the binder's size instead.
struct NewPageSheet: View {
    let open: (Page) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.analytics) private var analytics

    var body: some View {
        NewBinderSheet(
            heading: "New page", namePrompt: "Page name",
            note: "You can change it later from the page's menu."
        ) { title, layout in
            open(BinderStore(context: context).createDraftPage(title: title, layout: layout))
            analytics.track(.pageCreated, ["draft": "true"])
        }
    }
}
