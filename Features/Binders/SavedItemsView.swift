import SwiftUI

/// Binders › Saved: pages and binders you saved from other collectors. They
/// still belong to whoever made them; Add to my binder makes a copy you can
/// change (owner, 2026-12-23). Saving needs an account, so signed out it
/// offers sign-in.
struct SavedItemsView: View {
    /// From the Binders tab's search bar.
    var searchText = ""

    @Environment(AuthService.self) private var auth
    @Environment(\.social) private var social
    @State private var items: SavedItems?
    @State private var failed = false
    @State private var showSignIn = false

    var body: some View {
        Group {
            if auth.session == nil {
                EmptyStateView(
                    title: "Save pages and binders",
                    message: "Sign in, then tap Save on any page or binder in Discover to keep it here.",
                    actionTitle: "Sign in",
                    actionKind: .selected
                ) { showSignIn = true }
            } else if let items, !items.isEmpty {
                list(items.matching(searchText))
            } else if items != nil {
                EmptyStateView(
                    title: "Nothing saved yet",
                    message: "Tap Save on a page or binder in Discover to keep it here."
                )
            } else if failed {
                EmptyStateView(
                    title: "Couldn't load Saved",
                    message: "Check your connection and try again.",
                    actionTitle: "Try again",
                    actionKind: .selected
                ) { Task { await load() } }
            } else {
                SkeletonPageGrid().padding(BindleSpacing.pageMargin)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        // Reloads each time it shows (also back from a page you unsaved).
        .onAppear { Task { await load() } }
        .onChange(of: auth.session?.userID) {
            items = nil
            Task { await load() }
        }
        .sheet(isPresented: $showSignIn) {
            SignInPromptSheet(message: "Sign in to save pages and binders." + SignInPromptSheet.localDataNote)
        }
        .accessibilityIdentifier("binders.saved")
    }

    private static let columns = [
        GridItem(.flexible(), spacing: BindleSpacing.sm, alignment: .top), GridItem(.flexible(), alignment: .top),
    ]

    private func list(_ items: SavedItems) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BindleSpacing.md) {
                if items.isEmpty {
                    Text("Nothing saved matches.")
                        .font(BindleFont.body)
                        .foregroundStyle(BindleColor.secondaryInk)
                        .accessibilityIdentifier("saved.noMatches")
                }
                if !items.binders.isEmpty {
                    SectionTitle(title: "Binders", detail: "\(items.binders.count)")
                    ForEach(items.binders) { binder in
                        NavigationLink(value: PublicBinderRoute(id: binder.id)) { PublicBinderRow(binder: binder) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("saved.binder.\(binder.title)")
                    }
                }
                if !items.pages.isEmpty {
                    SectionTitle(title: "Pages", detail: "\(items.pages.count)")
                    LazyVGrid(columns: Self.columns, spacing: BindleSpacing.md) {
                        ForEach(items.pages) { page in
                            NavigationLink(value: page) { PublicPageCell(page: page) }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("saved.page.\(page.title)")
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, BindleSpacing.pageMargin)
            .padding(.vertical, BindleSpacing.md)
        }
        .refreshable { await load() }
    }

    private func load() async {
        guard let user = auth.session?.userID else { return }
        do {
            let loaded = try await social.savedItems()
            guard auth.session?.userID == user else { return }
            items = loaded
            failed = false
        } catch {
            if items == nil { failed = true }
        }
    }
}
