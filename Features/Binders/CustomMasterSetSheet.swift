import SwiftUI

/// A custom master set (PRD v1.4 B, Pro): pick a Pokémon or its family, a
/// language and, if you like, a run of sets. The catalog finds the cards,
/// oldest set first; leave out any you don't want, then make the binder.
struct CustomMasterSetSheet: View {
    var onCreate: (Binder) -> Void

    @Environment(\.cardCatalog) private var catalog
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var custom = CustomMasterSet()
    @State private var layout: PageLayout = .pocket9
    @State private var sets: [CardSetSummary] = []
    /// The cards found, once searched; nil while choosing.
    @State private var found: [CardRef]?
    @State private var isSearching = false
    @State private var left: Set<String> = []
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Group {
                if let found { review(found) } else { criteria }
            }
            .scrollContentBackground(.hidden)
            .background(BindleColor.background)
            .navigationTitle(found == nil ? "Custom master set" : custom.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(found == nil ? "Cancel" : "Back") {
                        if found == nil { dismiss() } else { found = nil }
                    }
                }
            }
            .task(id: custom.language) { await loadSets() }
        }
    }

    // MARK: Criteria

    private var criteria: some View {
        Form {
            Section {
                BindleSearchField(text: $custom.pokemon, prompt: "Pokémon name") { search() }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                    .accessibilityIdentifier("customSet.pokemon")
                if let family = custom.family, family.count > 1 {
                    Toggle("Include its evolution family", isOn: $custom.includesFamily)
                        .tint(BindleColor.accent)
                        .accessibilityIdentifier("customSet.family")
                }
            } header: {
                Text("Pokémon")
            } footer: {
                Text(pokemonFooter)
            }
            Section("Language") {
                OptionBoxes(
                    options: CardLanguage.allCases,
                    selection: $custom.language,
                    title: { $0 == .en ? "English" : "Japanese" },
                    identifier: "customSet.language"
                )
                .listRowBackground(Color.clear)
            }
            setsSection
            Section {
                Button(isSearching ? "Finding cards…" : "Find cards") { search() }
                    .disabled(custom.species.isEmpty || isSearching)
                    .accessibilityIdentifier("customSet.find")
                if let errorText {
                    Text(errorText).font(BindleFont.meta).foregroundStyle(BindleColor.error)
                }
            }
        }
        .onChange(of: custom.language) { _, _ in
            custom.firstSet = nil
            custom.lastSet = nil
        }
    }

    private var pokemonFooter: String {
        if custom.language == .ja {
            return "Japanese cards use Japanese names, as printed, like ピカチュウ."
        }
        if custom.includesFamily, let family = custom.family {
            return family.joined(separator: ", ")
        }
        return "Every card with this Pokémon in its name, like Pikachu ex or Ash's Pikachu."
    }

    private var setsSection: some View {
        let ordered = CustomMasterSet.releaseOrder(sets)
        return Section {
            Picker("From", selection: $custom.firstSet) {
                Text("First set").tag(CardSetSummary?.none)
                ForEach(ordered) { Text($0.name).tag(Optional($0)) }
            }
            .accessibilityIdentifier("customSet.from")
            Picker("To", selection: $custom.lastSet) {
                Text("Latest set").tag(CardSetSummary?.none)
                ForEach(ordered) { Text($0.name).tag(Optional($0)) }
            }
            .accessibilityIdentifier("customSet.to")
        } header: {
            Text("Sets")
        } footer: {
            Text("Every set, or only a run of them, like one era. Sets are in release order.")
        }
    }

    // MARK: Review

    private func review(_ cards: [CardRef]) -> some View {
        let picked = cards.filter { !left.contains($0.id) }
        let pageCount = (picked.count + layout.capacity - 1) / layout.capacity
        return Form {
            if cards.isEmpty {
                Section {
                    Text("No \(custom.language == .ja ? "Japanese" : "English") cards found for "
                         + "\(custom.species.joined(separator: ", ")). Check the spelling, or try every set.")
                        .accessibilityIdentifier("customSet.noCards")
                }
            } else {
                Section {
                    Picker("Page size", selection: $layout) {
                        ForEach(PageLayout.allCases) { Text($0.title).tag($0) }
                    }
                    Text("\(picked.count) cards on \(pageCount) page\(pageCount == 1 ? "" : "s"), oldest set first. "
                         + "Every card starts as wanted.")
                        .accessibilityIdentifier("customSet.count")
                    Button("Create custom set") { create(picked) }
                        .disabled(picked.isEmpty)
                        .accessibilityIdentifier("customSet.create")
                }
                Section {
                    ForEach(cards) { card in row(card) }
                } header: {
                    Text("Cards")
                } footer: {
                    Text("Tap a card to leave it out.")
                }
            }
        }
    }

    private func row(_ card: CardRef) -> some View {
        let isPicked = !left.contains(card.id)
        return Button {
            if isPicked { left.insert(card.id) } else { left.remove(card.id) }
        } label: {
            HStack(spacing: BindleSpacing.sm) {
                CardThumbnail(card: card, cornerRadius: 4)
                    .frame(width: 36, height: 36 / CardThumbnail.aspectRatio)
                    .opacity(isPicked ? 1 : 0.4)
                VStack(alignment: .leading, spacing: 2) {
                    Text(card.name).font(BindleFont.body).foregroundStyle(BindleColor.ink)
                    Text("\(card.setName) · \(card.number)")
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                }
                Spacer(minLength: 0)
                Image(systemName: isPicked ? "checkmark.square.fill" : "square")
                    .foregroundStyle(isPicked ? BindleColor.ink : BindleColor.secondaryInk)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityAddTraits(isPicked ? .isSelected : [])
        .accessibilityIdentifier("customSet.card.\(card.id)")
    }

    // MARK: Actions

    private func loadSets() async {
        sets = (try? await catalog.sets(language: custom.language)) ?? []
    }

    private func search() {
        guard !custom.species.isEmpty, !isSearching else { return }
        isSearching = true
        errorText = nil
        Task {
            defer { isSearching = false }
            do {
                let cards = try await custom.cards(from: catalog, sets: sets)
                left = []
                found = cards
            } catch {
                errorText = "Cards didn't load. Check your connection and try again."
            }
        }
    }

    private func create(_ cards: [CardRef]) {
        let binder = BinderStore(context: context).createCustomSet(custom, cards: cards, layout: layout)
        dismiss()
        onCreate(binder)
    }
}
