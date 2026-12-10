import SwiftUI

/// Pushes page search from the top of the Discover feed.
struct DiscoverSearchRoute: Hashable {}

/// What a Discover search asks for: pages with a Pokémon, a creator by
/// username, or both. "@name" looks up only the creator.
struct DiscoverQuery: Equatable {
    let species: String
    let creatorUsername: String?

    init(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("@") {
            species = ""
            creatorUsername = Self.username(String(trimmed.dropFirst()))
        } else {
            species = trimmed
            creatorUsername = Self.username(trimmed)
        }
    }

    /// Usernames are 3-20 of a-z, 0-9 and underscore, stored lowercase.
    private static func username(_ text: String) -> String? {
        let lower = text.lowercased()
        let allowed = Set("abcdefghijklmnopqrstuvwxyz0123456789_")
        guard (3...20).contains(lower.count), lower.allSatisfy(allowed.contains) else { return nil }
        return lower
    }
}

/// The search field at the top of the feed. Tapping it opens page search.
struct DiscoverSearchBar: View {
    var body: some View {
        NavigationLink(value: DiscoverSearchRoute()) {
            HStack(spacing: BindleSpacing.xs) {
                Image(systemName: "magnifyingglass")
                // Short so it never truncates; the full hint is spoken.
                Text("Search pages")
                Spacer(minLength: 0)
            }
            .font(BindleFont.body)
            .foregroundStyle(BindleColor.secondaryInk)
            .padding(.horizontal, 12)
            .frame(minHeight: 40)
            .background(Capsule().fill(BindleColor.surface))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Search pages")
        .accessibilityHint("Find public pages by Pokémon or creator")
        .accessibilityIdentifier("discover.search")
    }
}

/// Page search on Discover: pages with a Pokémon, plus a creator match.
struct DiscoverSearchView: View {
    @Environment(\.discovery) private var discovery
    @State private var text = ""
    @State private var model: PageSearchModel?
    @State private var creator: CreatorProfile?
    /// The field takes focus on first open: the user tapped a search bar.
    @State private var searching = false

    var body: some View {
        VStack(spacing: 0) {
            if let model {
                PageFilterBar(model: model)
                if let creator { creatorRow(creator) }
                PageSearchResults(model: model, emptyHint: "Search a Pokémon, like Entei, or a creator, like @ash.")
            }
            Spacer(minLength: 0)
        }
        .background(BindleColor.background)
        .navigationTitle("Search pages")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(
            text: $text, isPresented: $searching,
            placement: .navigationBarDrawer(displayMode: .always), prompt: "Pokémon or @creator"
        )
        .onAppear {
            // Only the first time, so coming back from a page keeps the keyboard down.
            guard model == nil else { return }
            model = PageSearchModel(discovery: discovery)
            searching = true
        }
        .onChange(of: text) { _, newValue in
            model?.species = DiscoverQuery(newValue).species
        }
        .task(id: DiscoverQuery(text).creatorUsername) { await lookUpCreator() }
    }

    private func creatorRow(_ creator: CreatorProfile) -> some View {
        NavigationLink(value: CreatorRoute(username: creator.username)) {
            HStack(spacing: BindleSpacing.xs) {
                Image(systemName: "person.crop.circle")
                    .font(.title3)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("@\(creator.username)")
                        .font(BindleFont.body.weight(.semibold))
                        .foregroundStyle(BindleColor.ink)
                    Text("\(creator.pageCount) page\(creator.pageCount == 1 ? "" : "s") · \(creator.savesReceived) saves")
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, BindleSpacing.sm)
            .padding(.vertical, BindleSpacing.xs)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("discover.creator.\(creator.username)")
    }

    private func lookUpCreator() async {
        guard let username = DiscoverQuery(text).creatorUsername else {
            creator = nil
            return
        }
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        let found = try? await discovery.creator(username: username)
        guard !Task.isCancelled else { return }
        creator = found
    }
}
