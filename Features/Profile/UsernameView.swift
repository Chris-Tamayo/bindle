import SwiftUI

/// Pick a username. Required before publishing (PRD: accounts and sync).
struct UsernameView: View {
    @Environment(AuthService.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @State private var username = ""
    @State private var check = UsernameCheck.typing
    @State private var errorText: String?
    @State private var isSaving = false
    @FocusState private var isFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    UsernameField(prompt: "username", text: $username, isFocused: $isFocused, identifier: "username.field")
                        // With the field's own padding, lines up with the rules below.
                        .listRowInsets(EdgeInsets(top: 0, leading: BindleSpacing.xxs, bottom: 0, trailing: 0))
                } footer: {
                    VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
                        if let errorText {
                            Text(errorText).foregroundStyle(BindleColor.error)
                        } else {
                            UsernameStatusLine(check: check, username: username)
                        }
                        Text("Shown on pages you publish.").foregroundStyle(BindleColor.secondaryInk)
                    }
                    .font(BindleFont.meta)
                }
            }
            .scrollContentBackground(.hidden)
            .background(BindleColor.background)
            .navigationTitle("Choose a username")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    HeaderTextButton(title: "Later") { dismiss() }
                }
                .plainToolbarItem()
                ToolbarItem(placement: .confirmationAction) {
                    HeaderTextButton(title: "Save", weight: .semibold) { save() }
                        .disabled(isSaving || !check.allowsSaving)
                }
                .plainToolbarItem()
            }
            .onAppear { username = auth.profile?.username ?? "" }
            .checksUsername($username, current: auth.profile?.username, into: $check)
            .onChange(of: username) { errorText = nil }
        }
    }

    private func save() {
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await auth.claimUsername(username)
                dismiss()
            } catch SupabaseError.message(let message) {
                check = .problem(message)
            } catch {
                errorText = Self.message(for: error)
            }
        }
    }

    static func message(for error: Error) -> String {
        switch error {
        case SupabaseError.message(let message): message
        case SupabaseError.offline: "You're offline. Connect and try again."
        default: "Couldn't save your username. Try again."
        }
    }
}
