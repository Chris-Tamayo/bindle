import SwiftUI

/// Publish a page: preview, a reminder of what becomes public, then publish
/// (PRD: Publishing). Asks for sign-in and a username only at this point.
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
    @Environment(\.themes) private var themes
    @State private var theme: WeeklyTheme?
    /// Off by default: joining a theme is the creator's choice.
    @State private var joinTheme = false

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
                    if let theme, !page.isPublic, auth.session != nil, !auth.needsUsername {
                        themeToggle(theme)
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
            .navigationTitle(page.isPublic ? "Published" : "Publish page")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
            .sheet(isPresented: $showUsername) { UsernameView() }
            .task { theme = await themes.currentTheme() }
            .task(id: auth.session?.userID) {
                if auth.session != nil, auth.profile == nil { try? await auth.loadProfile() }
            }
        }
    }

    private var notice: String {
        """
        Anyone can see this page's cards, title, tags, your username, and its likes and saves. \
        How many cards you own shows as a completion count. Copies other people save stay theirs \
        if you unpublish later.
        """
    }

    @ViewBuilder
    private var action: some View {
        if auth.session == nil {
            SignInOptionsView(
                title: "Sign in to publish",
                subtitle: "Your page goes public under your username." + SignInPromptSheet.localDataNote
            )
        } else if auth.needsUsername {
            Button("Choose a username") { showUsername = true }
                .buttonStyle(PillButtonStyle())
        } else if page.isPublic {
            Button("Unpublish") { run(publish: false) }
                .buttonStyle(PillButtonStyle(kind: .secondary))
                .disabled(isWorking)
        } else {
            Button(isWorking ? "Publishing…" : "Publish") { run(publish: true) }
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

    /// Weekly themes (PRD v1.1): a page published this week can join the
    /// running theme. It gets the theme's tag, which is public like any tag.
    private func themeToggle(_ theme: WeeklyTheme) -> some View {
        Toggle(isOn: $joinTheme) {
            VStack(alignment: .leading, spacing: BindleSpacing.tight) {
                Text("Add to this week's theme")
                    .font(BindleFont.body(.semibold))
                    .foregroundStyle(BindleColor.ink)
                Text("\(theme.title). Adds \(theme.hashtag) to this page.")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .tint(BindleColor.accentFill)
        .accessibilityIdentifier("publish.theme")
    }

    private func run(publish: Bool) {
        guard let session = auth.session, let http = configuration.supabaseHTTP else { return }
        isWorking = true
        errorText = nil
        Task {
            defer { isWorking = false }
            let token: @Sendable () async throws -> String = { [auth] in try await auth.validAccessToken() }
            do {
                if publish, joinTheme, let theme {
                    page.tags = theme.tags(adding: page.tags)
                    page.updatedAt = .now
                    page.needsSync = true
                    BinderStore(context: context).persist()
                }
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
