import SwiftUI

/// The text field on both username screens. An x at the end clears it, so
/// trying another name starts from blank (Chris, 2026-12-24). The "@" is part of
/// the field, so one that's typed or pasted is dropped.
struct UsernameField: View {
    let prompt: String
    @Binding var text: String
    var isFocused: FocusState<Bool>.Binding
    let identifier: String

    var body: some View {
        HStack(spacing: 0) {
            Text("@")
                .foregroundStyle(BindleColor.secondaryInk)
                .padding(.leading, BindleSpacing.sm)
                .accessibilityHidden(true)
            TextField(prompt, text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused(isFocused)
                .padding(.vertical, BindleSpacing.row)
                .padding(.leading, BindleSpacing.tight)
                .accessibilityIdentifier(identifier)
            if !text.isEmpty {
                Button {
                    text = ""
                    isFocused.wrappedValue = true
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(BindleIcon.row)
                        // Any larger and it runs over the field's border.
                        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                        .foregroundStyle(BindleColor.secondaryInk)
                        .frame(width: BindleMetrics.minTapTarget, height: BindleMetrics.minTapTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear username")
                .accessibilityIdentifier("\(identifier).clear")
            }
        }
        .frame(minHeight: BindleMetrics.fieldHeight)
        .onChange(of: text) { _, new in
            if new.hasPrefix("@") { text = String(new.drop { $0 == "@" }) }
        }
    }
}

/// The line under the field: the rules, then whether the name is free.
struct UsernameStatusLine: View {
    let check: UsernameCheck
    let username: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: BindleSpacing.xs) {
            switch check {
            case .typing:
                Text(UsernameRules.hint)
            case .checking:
                ProgressView().controlSize(.mini)
                    // Centered on the letters. A spinner has no baseline of its
                    // own, so it hung low and pushed the lines below down.
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4.5 }
                Text("Checking…")
            case .available:
                Image(systemName: "checkmark.circle.fill").accessibilityHidden(true)
                Text("@\(UsernameRules.normalized(username)) is available")
            case .problem(let message):
                Image(systemName: "exclamationmark.circle").accessibilityHidden(true)
                Text(message)
            case .unknown:
                Text("Couldn't check this name. You can still continue.")
            }
        }
        .font(BindleFont.meta)
        .foregroundStyle(color)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("username.status")
        .onChange(of: check) { _, new in announce(new) }
    }

    private var color: Color {
        switch check {
        case .available: BindleColor.success
        case .problem: BindleColor.error
        case .typing, .checking, .unknown: BindleColor.secondaryInk
        }
    }

    private func announce(_ check: UsernameCheck) {
        let words: String? = switch check {
        case .available: "Available"
        case .problem(let message): message
        case .typing, .checking, .unknown: nil
        }
        if let words { UIAccessibility.post(notification: .announcement, argument: words) }
    }
}

extension View {
    /// Keeps `check` up to date with `username`: the app's own rules at once,
    /// the server when typing pauses. `current` needs no check.
    func checksUsername(_ username: Binding<String>, current: String? = nil, into check: Binding<UsernameCheck>) -> some View {
        modifier(ChecksUsername(username: username, current: current, check: check))
    }
}

private struct ChecksUsername: ViewModifier {
    /// A binding, so the check reads the field as it is now, never a copy from
    /// before the last keystroke.
    @Binding var username: String
    let current: String?
    @Binding var check: UsernameCheck
    @Environment(AuthService.self) private var auth

    func body(content: Content) -> some View {
        content
            // Before the next tap can land, so an old "available" never counts for a new name.
            .onChange(of: username, initial: true) { _, new in check = isCurrent(new) ? .typing : UsernameCheck(typed: new) }
            .task(id: username) {
                guard !isCurrent(username), UsernameCheck(typed: username) == .checking else { return }
                try? await Task.sleep(for: UsernameCheck.pause)
                guard !Task.isCancelled else { return }
                let asked = username
                let result = await auth.checkUsername(asked)
                // A newer name has its own check.
                if !Task.isCancelled, asked == username { check = result }
            }
    }

    private func isCurrent(_ name: String) -> Bool { UsernameRules.normalized(name) == current }
}
