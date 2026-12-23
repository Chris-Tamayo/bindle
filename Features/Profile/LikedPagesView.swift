import SwiftUI

/// Profile › Liked: the public pages you liked, newest like first. Only you
/// see it: creators get a count, never names (owner, 2026-12-23).
struct LikedPagesView: View {
    let signIn: () -> Void

    @Environment(AuthService.self) private var auth
    @Environment(\.social) private var social
    @State private var model: LikedPagesModel?

    var body: some View {
        Group {
            if auth.session == nil {
                EmptyStateView(
                    title: "Pages you like",
                    message: "Sign in, then tap the heart on any page in Discover to find it here. Only you can see your likes.",
                    actionTitle: "Sign in",
                    actionKind: .selected
                ) { signIn() }
            } else if let model, let pages = model.pages {
                if pages.isEmpty {
                    EmptyStateView(
                        title: "No liked pages yet",
                        message: "Tap the heart on a page in Discover to find it here. Only you can see your likes."
                    )
                } else {
                    grid(pages, model: model)
                }
            } else if model?.failed == true {
                EmptyStateView(
                    title: "Couldn't load your likes",
                    message: "Check your connection and try again.",
                    actionTitle: "Try again",
                    actionKind: .selected
                ) { reload() }
            } else {
                SkeletonPageGrid().padding(BindleSpacing.pageMargin)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        // Reloads each time it shows (also back from a page you unliked).
        .onAppear { reload() }
        .onChange(of: auth.session?.userID) {
            model = nil
            reload()
        }
        .accessibilityIdentifier("profile.liked")
    }

    private static let columns = [
        GridItem(.flexible(), spacing: BindleSpacing.sm, alignment: .top), GridItem(.flexible(), alignment: .top),
    ]

    private func grid(_ pages: [PublicPage], model: LikedPagesModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BindleSpacing.md) {
                Label("Only you can see your likes.", systemImage: "lock")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .accessibilityIdentifier("liked.private")
                LazyVGrid(columns: Self.columns, spacing: BindleSpacing.md) {
                    ForEach(pages) { page in
                        NavigationLink(value: page) { PublicPageCell(page: page) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("liked.page.\(page.title)")
                            .onAppear {
                                if page.id == pages.last?.id { Task { await model.loadMore() } }
                            }
                    }
                }
            }
            .padding(.horizontal, BindleSpacing.pageMargin)
            .padding(.vertical, BindleSpacing.md)
        }
        .refreshable { await model.load() }
    }

    private func reload() {
        guard auth.session != nil else { return }
        let current = model ?? LikedPagesModel(social: social)
        model = current
        Task { await current.load() }
    }
}
