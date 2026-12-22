import SwiftUI

/// Pick a username. Required before publishing (PRD: accounts and sync).
struct UsernameView: View {
    @Environment(AuthService.self) private var auth
    @Environment(\.dismiss) private var dismiss
    @State private var username = ""
    @State private var errorText: String?
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("username", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("username.field")
                } footer: {
                    Text(errorText ?? "3-20 lowercase letters, numbers or underscores. Shown on pages you publish.")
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
                        .disabled(isSaving || username.trimmingCharacters(in: .whitespaces).count < 3)
                }
                .plainToolbarItem()
            }
            .onAppear { username = auth.profile?.username ?? "" }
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
                errorText = message
            } catch SupabaseError.offline {
                errorText = "You're offline. Connect and try again."
            } catch {
                errorText = "Couldn't save your username. Try again."
            }
        }
    }
}
