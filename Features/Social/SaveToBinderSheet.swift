import SwiftData
import SwiftUI

/// Choose a binder (or make one), save the copy, then offer to open
/// it (PRD: Copy flow, steps 3-7).
struct SaveToBinderSheet: View {
    let model: PageSocialModel
    let isOwnPage: Bool

    @Environment(AuthService.self) private var auth
    @Environment(SyncEngine.self) private var sync
    @Environment(\.social) private var social
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ProStore.self) private var pro
    @Environment(\.analytics) private var analytics
    @Query(filter: #Predicate<Binder> { $0.archivedAt == nil }, sort: \Binder.sortOrder)
    private var binders: [Binder]
    @Query private var pages: [Page]
    @Query(filter: #Predicate<OwnedCard> { $0.isOwned == true }) private var ownedCards: [OwnedCard]

    @State private var newBinderTitle = ""
    @State private var isWorking = false
    @State private var errorText: String?
    @State private var outcome: PageSaver.Outcome?
    @State private var showUsername = false
    @State private var showPaywall = false

    private var access: BinderAccess { BinderAccess(pages: pages, isPro: pro.isPro) }

    var body: some View {
        NavigationStack {
            Group {
                if let outcome {
                    SavedCopyView(outcome: outcome, isOwnPage: isOwnPage) { dismiss() }
                } else {
                    chooser
                }
            }
            .background(BindleColor.background)
            .navigationTitle(isOwnPage ? "Duplicate page" : "Add to my binder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    HeaderTextButton(title: outcome == nil ? "Cancel" : "Done") { dismiss() }
                }
                .plainToolbarItem()
            }
            .sheet(isPresented: $showUsername) { UsernameView() }
            .sheet(isPresented: $showPaywall) { PaywallView(reason: .pages) }
            .task {
                if auth.session != nil, auth.profile == nil { try? await auth.loadProfile() }
            }
        }
    }

    private var chooser: some View {
        let owned = OwnedSet(ownedCards)
        return List {
            Section {
                PagePreview(grid: model.page.grid.marked(owned))
                    .frame(maxWidth: 220)
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                Text(isOwnPage
                     ? "This is your page, so this makes a duplicate. Duplicates don't count as saves."
                     : AlreadyOwned.note(for: [model.page.grid], owning: owned))
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
            }
            if !isOwnPage, auth.needsUsername {
                Section {
                    Button("Choose a username to add pages") { showUsername = true }
                }
            }
            Section("Choose a binder") {
                ForEach(AddToPageRules.binders(binders)) { binder in
                    Button {
                        // The free plan holds 20 pages; past that, the paywall opens.
                        if access.canAddPages() { save(into: binder) } else { showPaywall = true }
                    } label: {
                        LabeledContent(binder.title, value: pageCountLabel(binder))
                    }
                    .foregroundStyle(BindleColor.ink)
                    .accessibilityIdentifier("save.binder.\(binder.title)")
                }
                HStack {
                    TextField("New binder", text: $newBinderTitle)
                        .accessibilityIdentifier("save.newBinder")
                    Button("Create") {
                        guard access.canAddPages() else {
                            showPaywall = true
                            return
                        }
                        let binder = BinderStore(context: context).createBinder(title: newBinderTitle, layout: model.page.grid.layout)
                        newBinderTitle = ""
                        analytics.track(.binderCreated, ["from": "save"])
                        save(into: binder)
                    }
                    .disabled(newBinderTitle.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .disabled(isWorking || (!isOwnPage && auth.needsUsername))
            if isWorking {
                ProgressView().frame(maxWidth: .infinity)
            }
            if let errorText {
                Text(errorText).font(BindleFont.meta).foregroundStyle(BindleColor.error)
            }
        }
        .scrollContentBackground(.hidden)
    }

    private func pageCountLabel(_ binder: Binder) -> String {
        let count = binder.pages.count
        return "\(count) page\(count == 1 ? "" : "s")"
    }

    private func save(into binder: Binder) {
        isWorking = true
        errorText = nil
        Task {
            defer { isWorking = false }
            do {
                // The server makes the copy, in a binder this account owns.
                if !isOwnPage, let user = auth.session?.userID {
                    try sync.checkBindersBelong(to: user, context: context)
                }
                let saved = try await PageSaver(context: context, social: social)
                    .save(model.page, into: binder, isOwnPage: isOwnPage)
                if let result = saved.result {
                    model.recordSave(result)
                    analytics.track(.pageSaved, ["pageId": model.page.id.uuidString, "counted": "\(result.counted)"])
                }
                outcome = saved
            } catch {
                errorText = PageSocialModel.message(for: error, doing: "add this page")
            }
        }
    }
}

/// Success state: where it went, the credit line, and the next action.
private struct SavedCopyView: View {
    let outcome: PageSaver.Outcome
    let isOwnPage: Bool
    let done: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BindleSpacing.md) {
                PagePreview(grid: outcome.page.grid)
                    .frame(maxWidth: 260)
                    .frame(maxWidth: .infinity)
                Text("Added to \(outcome.page.binder?.title ?? "your binder")")
                    .font(BindleFont.title)
                    .tracking(BindleTracking.title)
                    .foregroundStyle(BindleColor.ink)
                    .accessibilityIdentifier("save.success")
                if let creator = outcome.page.sourceCreatorUsername {
                    Text("Inspired by @\(creator)")
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                }
                NavigationLink {
                    PageBuilderView(page: outcome.page)
                } label: {
                    Text(isOwnPage ? "Open the duplicate" : "Open the page")
                }
                .buttonStyle(PillButtonStyle())
                .accessibilityIdentifier("save.markOwned")
            }
            .padding(BindleSpacing.pageMargin)
        }
    }
}
