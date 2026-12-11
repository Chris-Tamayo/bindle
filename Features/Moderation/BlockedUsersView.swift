import SwiftUI

/// Profile › Blocked collectors.
struct BlockedUsersView: View {
    @Environment(\.moderation) private var moderation
    @State private var blocked: [BlockedUser]?
    @State private var errorText: String?

    var body: some View {
        List {
            if let blocked, blocked.isEmpty {
                Text("You haven't blocked anyone.").foregroundStyle(BindleColor.secondaryInk)
            }
            ForEach(blocked ?? []) { user in
                HStack {
                    Text(user.username.map { "@\($0)" } ?? "Collector")
                    Spacer()
                    Button("Unblock") { unblock(user) }
                        .buttonStyle(.borderless)
                }
            }
            if let errorText {
                Text(errorText).font(BindleFont.meta).foregroundStyle(BindleColor.error)
            }
        }
        .overlay { if blocked == nil, errorText == nil { ProgressView() } }
        .navigationTitle("Blocked collectors")
        .plainBackButton()
        .task { await load() }
        .refreshable { await load() }
    }

    private func load() async {
        do {
            blocked = try await moderation.blockedUsers()
            errorText = nil
        } catch {
            errorText = PageSocialModel.message(for: error, doing: "load your blocked list")
        }
    }

    private func unblock(_ user: BlockedUser) {
        Task {
            do {
                try await moderation.unblock(user.id)
                blocked?.removeAll { $0.id == user.id }
            } catch {
                errorText = PageSocialModel.message(for: error, doing: "unblock")
            }
        }
    }
}

/// The rules shown before publishing and from Profile (PRD: Community rules).
struct CommunityRulesView: View {
    var body: some View {
        List {
            Section {
                rule("Share binder pages", "Pages are about cards: what you have, what you want, how you'd lay them out.")
                rule("Keep it kind", "No harassment, hate, or targeting other collectors.")
                rule("Keep it clean", "Titles, descriptions and tags must be fit for all ages.")
                rule("Be yourself", "Don't pretend to be another collector, a shop or a brand.")
                rule("No selling or spam", "Don't use pages for ads, trades for money, links or repeated posts.")
                rule("No proxies or fakes", "Don't promote counterfeit or proxy cards.")
            } footer: {
                Text("Pages that get several reports are hidden until reviewed. "
                     + "Breaking the rules can get pages removed or an account suspended.")
            }
        }
        .navigationTitle("Community rules")
        .plainBackButton()
    }

    private func rule(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
            Text(title).font(BindleFont.body(.semibold))
            Text(text).font(BindleFont.meta).foregroundStyle(BindleColor.secondaryInk)
        }
        .padding(.vertical, BindleSpacing.xxs)
    }
}
