import SwiftUI

/// Pick a set and language, then generate a binder in set order with every
/// card wanted (PRD: Master sets).
struct CompleteSetSheet: View {
    /// Adds the set's pages to this binder instead of making a new one.
    var into: Binder?
    var onCreate: (Binder) -> Void

    @Environment(\.cardCatalog) private var catalog
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var language: CardLanguage = .en
    @State private var layout: PageLayout = .pocket9
    @State private var sets: [CardSetSummary] = []
    @State private var filter = ""
    @State private var chosen: CardSetSummary?
    @State private var cards: [CardRef]?
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Group {
                if let chosen { confirm(chosen) } else { setList }
            }
            .background(BindleColor.background)
            .navigationTitle(chosen?.name ?? "New master set")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(chosen == nil ? "Cancel" : "Back") {
                        if chosen == nil {
                            dismiss()
                        } else {
                            chosen = nil
                            cards = nil
                        }
                    }
                }
            }
            .task(id: language) { await loadSets() }
        }
    }

    private var setList: some View {
        List {
            Section {
                Picker("Language", selection: $language) {
                    ForEach(CardLanguage.allCases) { Text($0 == .en ? "English" : "Japanese").tag($0) }
                }
                .pickerStyle(.segmented)
            } footer: {
                Text("Japanese sets are their own sets with their own numbering.")
            }
            if let errorText {
                Text(errorText).font(BindleFont.meta).foregroundStyle(BindleColor.secondaryInk)
            }
            Section("Sets") {
                if sets.isEmpty, errorText == nil { SkeletonTextRows(count: 6) }
                ForEach(filteredSets) { set in
                    Button {
                        choose(set)
                    } label: {
                        LabeledContent(set.name, value: set.totalCards.map { "\($0) cards" } ?? "")
                    }
                    .foregroundStyle(BindleColor.ink)
                    .accessibilityIdentifier("masterSet.set.\(set.name)")
                }
            }
        }
        .searchable(text: $filter, prompt: "Find a set")
        .scrollContentBackground(.hidden)
    }

    private var filteredSets: [CardSetSummary] {
        filter.isEmpty ? sets : sets.filter { SearchNormalizer.matches(filter, in: $0.name) }
    }

    private func confirm(_ set: CardSetSummary) -> some View {
        Form {
            Section {
                Picker("Page size", selection: $layout) {
                    ForEach(PageLayout.allCases) { Text($0.title).tag($0) }
                }
            }
            Section {
                if let cards {
                    let pageCount = (cards.count + layout.capacity - 1) / layout.capacity
                    Text("\(cards.count) cards on \(pageCount) page\(pageCount == 1 ? "" : "s"), in set order. "
                         + "Every card starts as wanted.")
                    Text("Main set only. Reverse holos and other variants aren't included.")
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                    Button("Create master set") { create(set, cards: cards) }
                        .disabled(cards.isEmpty)
                        .accessibilityIdentifier("masterSet.create")
                } else if let errorText {
                    Text(errorText)
                } else {
                    SkeletonTextRows(count: 2)
                }
            }
        }
        .scrollContentBackground(.hidden)
    }

    private func loadSets() async {
        do {
            sets = try await catalog.sets(language: language)
            errorText = nil
        } catch {
            sets = []
            errorText = "Sets didn't load. Check your connection and try again."
        }
    }

    private func choose(_ set: CardSetSummary) {
        chosen = set
        cards = nil
        errorText = nil
        Task {
            do {
                cards = try await catalog.cards(inSet: set)
            } catch {
                errorText = "This set's cards didn't load. Try again."
            }
        }
    }

    private func create(_ set: CardSetSummary, cards: [CardRef]) {
        let store = BinderStore(context: context)
        let binder: Binder
        if let into {
            store.addCompleteSet(set, cards: cards, to: into, layout: layout)
            binder = into
        } else {
            binder = store.createCompleteSet(set, cards: cards, layout: layout)
        }
        dismiss()
        onCreate(binder)
    }
}
