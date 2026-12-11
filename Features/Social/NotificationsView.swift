import SwiftUI

/// In-app notifications: saves (aggregated), milestones, notices. Opening the
/// list marks everything read. No engagement bait (PRD: Notifications).
struct NotificationsView: View {
    @Environment(\.social) private var social
    @State private var items: [BindleNotification] = []
    @State private var phase = Phase.loading

    private enum Phase { case loading, loaded, failed(String) }

    var body: some View {
        List {
            switch phase {
            case .loading:
                SkeletonTextRows(count: 4)
            case .failed(let message):
                Text(message).font(BindleFont.body).foregroundStyle(BindleColor.secondaryInk)
            case .loaded where items.isEmpty:
                Text("Nothing yet. When someone saves one of your published pages, you'll see it here.")
                    .font(BindleFont.body)
                    .foregroundStyle(BindleColor.secondaryInk)
            case .loaded:
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.text)
                            .font(BindleFont.body(item.isUnread ? .semibold : .regular))
                            .foregroundStyle(BindleColor.ink)
                        Text(item.updatedAt.formatted(.relative(presentation: .named)))
                            .font(BindleFont.meta)
                            .foregroundStyle(BindleColor.secondaryInk)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(BindleColor.background)
        .navigationTitle("Notifications")
        .plainBackButton()
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        do {
            items = try await social.notifications()
            phase = .loaded
            if items.contains(where: \.isUnread) { try? await social.markNotificationsRead() }
        } catch {
            phase = .failed(PageSocialModel.message(for: error, doing: "load notifications"))
        }
    }
}

/// This month's creators, ranked by saves with likes as the tie-breaker.
struct LeaderboardView: View {
    @Environment(\.social) private var social
    @State private var board: Leaderboard?
    @State private var errorText: String?

    var body: some View {
        List {
            Section {
                if let board {
                    if board.entries.isEmpty {
                        Text("No saves yet this month. Publish a page and it could be first.")
                            .font(BindleFont.body)
                            .foregroundStyle(BindleColor.secondaryInk)
                    }
                    ForEach(board.entries) { entry in
                        NavigationLink(value: CreatorRoute(username: entry.username)) { row(entry) }
                    }
                } else if let errorText {
                    Text(errorText).font(BindleFont.body).foregroundStyle(BindleColor.secondaryInk)
                } else {
                    SkeletonTextRows(count: 5)
                }
            } footer: {
                Text("Ranked by how many different collectors saved a creator's pages this month. Likes break ties.")
                    .font(BindleFont.meta)
            }
        }
        .scrollContentBackground(.hidden)
        .background(BindleColor.background)
        .navigationTitle(board.map { $0.month.formatted(.dateTime.month(.wide)) } ?? "Leaderboard")
        .plainBackButton()
        .task {
            do {
                board = try await social.leaderboard()
            } catch {
                errorText = PageSocialModel.message(for: error, doing: "load the leaderboard")
            }
        }
    }

    private func row(_ entry: LeaderboardEntry) -> some View {
        HStack(spacing: BindleSpacing.sm) {
            Text("\(entry.rank)")
                .font(BindleFont.title.monospacedDigit())
                .foregroundStyle(BindleColor.secondaryInk)
                .frame(minWidth: 28, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text("@\(entry.username)").font(BindleFont.body(.semibold)).foregroundStyle(BindleColor.ink)
                Text("\(entry.saves) saves · \(entry.likes) likes\(entry.bestPageTitle.map { " · \($0)" } ?? "")")
                    .font(BindleFont.meta.monospacedDigit())
                    .foregroundStyle(BindleColor.secondaryInk)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
