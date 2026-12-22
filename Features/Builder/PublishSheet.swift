import SwiftUI

/// Make a page public (publish it to Discover) or private again: preview, a
/// reminder of what becomes public, then the button (PRD: Publishing). Asks for sign-in and a username only at this point.
struct PublishSheet: View {
    @Bindable var page: Page
    @Environment(AuthService.self) private var auth
    @Environment(SyncEngine.self) private var sync
    @Environment(\.appConfiguration) private var configuration
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.analytics) private var analytics

    @State private var isWorking = false
    @State private var errorText: String?
    @State private var showUsername = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: BindleSpacing.md) {
                    PagePreview(grid: page.grid)
                        .frame(maxWidth: 320)
                        .frame(maxWidth: .infinity)
                    Text(page.title)
                        .font(BindleFont.title)
                        .tracking(BindleTracking.title)
                        .foregroundStyle(BindleColor.ink)
                    Text(notice)
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                    if let discoverNote {
                        Text(discoverNote)
                            .font(BindleFont.meta)
                            .foregroundStyle(BindleColor.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("publish.fullNote")
                    }
                    action
                    if let errorText {
                        Text(errorText)
                            .font(BindleFont.meta)
                            .foregroundStyle(BindleColor.error)
                    }
                }
                .padding(BindleSpacing.pageMargin)
            }
            .background(BindleColor.background)
            .navigationTitle(page.isPublic ? "Public page" : "Make public")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    HeaderTextButton(title: "Close") { dismiss() }
                }
                .plainToolbarItem()
            }
            .sheet(isPresented: $showUsername) { UsernameView() }
            .task(id: auth.session?.userID) {
                if auth.session != nil, auth.profile == nil { try? await auth.loadProfile() }
            }
        }
    }

    /// Discover only shows full pages (owner, 2026-12-15), so say so before
    /// someone publishes a page with empty pockets.
    private var discoverNote: String? {
        let progress = page.grid.progress
        let filled = progress.filled, capacity = progress.capacity
        guard filled < capacity else { return nil }
        return "It shows on Discover once every pocket is filled (\(filled) of \(capacity) so far)."
    }

    private var notice: String {
        """
        Anyone can see this page's cards, title, tags, your username, and its likes and saves. \
        How many cards you own shows as a completion count. Copies other people save stay theirs \
        if you make it private later.
        """
    }

    @ViewBuilder
    private var action: some View {
        if auth.isSigningIn {
            SignInOptionsView(
                title: "Sign in to make it public",
                subtitle: "Your page goes public under your username." + SignInPromptSheet.localDataNote
            )
        } else if auth.needsUsername {
            Button("Choose a username") { showUsername = true }
                .buttonStyle(PillButtonStyle())
        } else if page.isPublic {
            Button("Make private") { run(publish: false) }
                .buttonStyle(PlainTextButtonStyle(weight: .semibold))
                .disabled(isWorking)
        } else {
            Button(isWorking ? "Publishing…" : "Make public") { run(publish: true) }
                .buttonStyle(PillButtonStyle())
                .disabled(isWorking || page.grid.progress.filled == 0)
                .accessibilityIdentifier("publish.confirm")
            if page.grid.progress.filled == 0 {
                Text("Add at least one card first.")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
            }
        }
    }

    private func run(publish: Bool) {
        guard let session = auth.session, let http = configuration.supabaseHTTP else { return }
        isWorking = true
        errorText = nil
        Task {
            defer { isWorking = false }
            let token: @Sendable () async throws -> String = { [auth] in try await auth.validAccessToken() }
            do {
                // The server needs this page before it can publish it, so
                // publishing turns sync on for this account.
                if sync.uploadConsent(for: session.userID) != true {
                    sync.setUploadConsent(true, for: session.userID)
                }
                await sync.sync(user: session.userID, remote: SupabaseSyncRemote(http: http, accessToken: token), context: context)
                if case .failed(let message) = sync.status { throw SupabaseError.message(message) }

                let service = PublishingService(http: http, accessToken: token)
                if publish {
                    try await service.publish(page.id)
                } else {
                    try await service.unpublish(page.id)
                }
                page.isPublic = publish
                BinderStore(context: context).persist()
                if publish {
                    analytics.track(.pagePublished, ["layout": page.grid.layout.rawValue, "cards": "\(page.grid.cards.count)"])
                    dismiss()
                }
            } catch SupabaseError.message(let message) {
                errorText = message
            } catch SupabaseError.offline {
                errorText = "You're offline. Publishing needs a connection."
            } catch {
                errorText = "Couldn't \(publish ? "publish" : "unpublish") right now. Try again."
            }
        }
    }
}
