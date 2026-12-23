import SwiftUI

/// One choice on a confirm sheet, such as "Sign out" or "Delete page".
struct ConfirmAction {
    let title: String
    /// The option in use now, in a `.list` prompt: a checkmark beside it.
    let isSelected: Bool
    let perform: () -> Void

    init(_ title: String, isSelected: Bool = false, perform: @escaping () -> Void) {
        self.title = title
        self.isSelected = isSelected
        self.perform = perform
    }
}

/// What a confirm sheet asks. The first action is the solid button; any others
/// are plain text; Cancel is always last, as plain text.
struct ConfirmPrompt: Identifiable {
    enum Style {
        /// A question with one or two answers.
        case buttons
        /// A longer set of options, as text rows with hairlines between them.
        case list
    }

    let id = UUID()
    let title: String
    var message: String?
    let actions: [ConfirmAction]
    var style = Style.buttons
    /// Nil only for a notice, where the one button already closes it.
    var cancelTitle: String? = "Cancel"

    /// Something to read, with OK to close it.
    static func notice(_ title: String, message: String) -> ConfirmPrompt {
        ConfirmPrompt(title: title, message: message, actions: [ConfirmAction("OK") {}], cancelTitle: nil)
    }
}

/// The look every bottom prompt shares: a title and a line of text over its
/// controls, as tall as they need (owner, 2026-12-22).
private struct PromptSheet<Controls: View>: View {
    let title: String
    var message: String?
    @ViewBuilder let controls: Controls

    /// The content's own height; the first value only shows until it is measured.
    @State private var height: CGFloat = 240

    var body: some View {
        // Scrolls only when large text makes it taller than the screen.
        ScrollView {
            VStack(alignment: .leading, spacing: BindleSpacing.md) {
                VStack(alignment: .leading, spacing: BindleSpacing.xs) {
                    Text(title)
                        .font(BindleFont.title)
                        .foregroundStyle(BindleColor.ink)
                        .accessibilityAddTraits(.isHeader)
                    if let message {
                        Text(message)
                            .font(BindleFont.body)
                            .foregroundStyle(BindleColor.secondaryInk)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                controls
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, BindleSpacing.pageMargin)
            .padding(.top, BindleSpacing.lg)
            .padding(.bottom, BindleSpacing.xs)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
        // Solid, so the screen behind never shows through.
        .presentationBackground(BindleColor.background)
    }
}

/// The plain last button that closes a prompt without doing anything.
private struct PromptCancelButton: View {
    var title = "Cancel"
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button { dismiss() } label: {
            Text(title).frame(maxWidth: .infinity)
        }
        .buttonStyle(PlainTextButtonStyle())
        .accessibilityIdentifier("confirmSheet.cancel")
    }
}

/// A question that slides up from the bottom edge. Show it with
/// `.confirmSheet`, not on its own.
private struct ConfirmSheet: View {
    let prompt: ConfirmPrompt
    let choose: (ConfirmAction) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        PromptSheet(title: prompt.title, message: prompt.message) {
            VStack(spacing: BindleSpacing.xs) {
                switch prompt.style {
                case .buttons: buttons
                case .list: list
                }
                if let cancelTitle = prompt.cancelTitle {
                    PromptCancelButton(title: cancelTitle)
                }
            }
        }
    }

    private var buttons: some View {
        ForEach(Array(prompt.actions.enumerated()), id: \.offset) { index, action in
            Button { pick(action) } label: {
                Text(action.title).frame(maxWidth: .infinity)
            }
            .buttonStyle(PillButtonStyle(kind: index == 0 ? .primary : .plain))
            .accessibilityIdentifier(index == 0 ? "confirmSheet.confirm" : "confirmSheet.option\(index)")
        }
    }

    private var list: some View {
        VStack(spacing: 0) {
            ForEach(Array(prompt.actions.enumerated()), id: \.offset) { index, action in
                Button { pick(action) } label: {
                    HStack(spacing: BindleSpacing.xs) {
                        Text(action.title).multilineTextAlignment(.leading)
                        if action.isSelected {
                            Spacer(minLength: 0)
                            Image(systemName: "checkmark").accessibilityHidden(true)
                        }
                    }
                    .padding(.vertical, BindleSpacing.xs)
                    .frame(maxWidth: .infinity, minHeight: BindleMetrics.fieldHeight, alignment: .leading)
                }
                .buttonStyle(PlainTextButtonStyle())
                .accessibilityAddTraits(action.isSelected ? .isSelected : [])
                .overlay(alignment: .bottom) {
                    Rectangle().fill(BindleColor.hairline).frame(height: BindleMetrics.hairlineWidth)
                }
                .accessibilityIdentifier("confirmSheet.option\(index)")
            }
        }
    }

    private func pick(_ action: ConfirmAction) {
        choose(action)
        dismiss()
    }
}

/// What a name sheet asks for, such as a binder's new title.
struct NamePrompt {
    let title: String
    let placeholder: String
    var current = ""
    var saveTitle = "Save"
    let save: (String) -> Void
}

/// One text field and a button, from the bottom edge. The keyboard is up from
/// the start, and an empty name can't be saved. Show it with `.nameSheet`.
private struct NameSheet: View {
    let prompt: NamePrompt
    @State private var name: String
    @FocusState private var isFocused: Bool
    @Environment(\.dismiss) private var dismiss

    init(prompt: NamePrompt) {
        self.prompt = prompt
        _name = State(initialValue: prompt.current)
    }

    private var isBlank: Bool { name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        PromptSheet(title: prompt.title) {
            VStack(spacing: BindleSpacing.sm) {
                TextField(prompt.placeholder, text: $name)
                    .font(BindleFont.body)
                    .padding(.horizontal, BindleSpacing.row)
                    .frame(minHeight: BindleMetrics.fieldHeight)
                    .background(Rectangle().fill(BindleColor.surface))
                    .overlay(Rectangle().strokeBorder(BindleColor.fieldBorder, lineWidth: BindleMetrics.hairlineWidth))
                    .focused($isFocused)
                    .submitLabel(.done)
                    .onSubmit(save)
                    .accessibilityIdentifier("nameSheet.field")
                VStack(spacing: BindleSpacing.xs) {
                    Button(action: save) {
                        Text(prompt.saveTitle).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PillButtonStyle())
                    .disabled(isBlank)
                    .accessibilityIdentifier("nameSheet.save")
                    PromptCancelButton()
                }
            }
        }
        .onAppear { isFocused = true }
    }

    private func save() {
        guard !isBlank else { return }
        prompt.save(name)
        dismiss()
    }
}

/// Runs the chosen action once the sheet has gone, so an action can show
/// another sheet or alert, or delete what the sheet was about.
private struct ConfirmSheetModifier<Item: Identifiable>: ViewModifier {
    @Binding var item: Item?
    let prompt: (Item) -> ConfirmPrompt
    @State private var chosen: ConfirmAction?

    func body(content: Content) -> some View {
        content.sheet(item: $item, onDismiss: {
            let action = chosen
            chosen = nil
            action?.perform()
        }, content: { item in
            ConfirmSheet(prompt: prompt(item)) { chosen = $0 }
        })
    }
}

/// Stands in for an item when a sheet is shown by a Bool.
private struct Asked: Identifiable {
    let id = 0
}

extension View {
    /// Asks about `item` in a sheet from the bottom edge. Swiping it down,
    /// tapping outside and Cancel all leave things as they were.
    func confirmSheet<Item: Identifiable>(
        item: Binding<Item?>, prompt: @escaping (Item) -> ConfirmPrompt
    ) -> some View {
        modifier(ConfirmSheetModifier(item: item, prompt: prompt))
    }

    func confirmSheet(isPresented: Binding<Bool>, prompt: @escaping () -> ConfirmPrompt) -> some View {
        confirmSheet(item: Binding<Asked?>(
            get: { isPresented.wrappedValue ? Asked() : nil },
            set: { isPresented.wrappedValue = $0 != nil }
        )) { _ in prompt() }
    }

    /// Asks for a name for `item` in a sheet from the bottom edge.
    func nameSheet<Item: Identifiable>(item: Binding<Item?>, prompt: @escaping (Item) -> NamePrompt) -> some View {
        sheet(item: item) { NameSheet(prompt: prompt($0)) }
    }

    func nameSheet(isPresented: Binding<Bool>, prompt: @escaping () -> NamePrompt) -> some View {
        sheet(isPresented: isPresented) { NameSheet(prompt: prompt()) }
    }
}
