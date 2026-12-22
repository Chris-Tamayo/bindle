import SwiftData
import SwiftUI

/// A binder or page someone sent as a link, opened in the app: look at it,
/// then save a copy to your own binders.
struct SharedItemView: View {
    let token: String

    @Environment(\.sharing) private var sharing
    @Environment(\.dismiss) private var dismiss
    @Environment(AuthService.self) private var auth

    private enum Load: Equatable {
        case loading
        case loaded(SharedItem)
        case missing
        case failed(String)
    }

    @State private var load: Load = .loading

    var body: some View {
        NavigationStack {
            content
                .background(BindleColor.background)
                .navigationTitle(navigationTitle)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        HeaderTextButton(title: "Close") { dismiss() }
                    }
                    .plainToolbarItem()
                }
        }
        .task(id: token) { await fetch() }
    }

    private var navigationTitle: String {
        if case .loaded(let item) = load { return item.kind == .binder ? "Shared binder" : "Shared page" }
        return "Shared link"
    }

    @ViewBuilder
    private var content: some View {
        switch load {
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityLabel("Loading the shared link")
        case .missing:
            EmptyStateView(
                title: "This link isn't working",
                message: "Whoever shared it may have stopped sharing, or deleted it."
            )
            .accessibilityIdentifier("shared.missing")
        case .failed(let message):
            EmptyStateView(title: "Couldn't open this link", message: message, actionTitle: "Try again",
                           actionKind: .selected) { Task { await fetch() } }
        case .loaded(let item):
            SharedItemContent(item: item, isOwn: isOwn(item))
        }
    }

    private func isOwn(_ item: SharedItem) -> Bool {
        guard let mine = auth.profile?.username, let owner = item.ownerUsername else { return false }
        return mine == owner
    }

    private func fetch() async {
        if case .loaded = load { return }
        load = .loading
        do {
            load = try await sharing.item(token: token).map(Load.loaded) ?? .missing
        } catch SupabaseError.offline {
            load = .failed("You're offline. Connect and try again.")
        } catch {
            load = .failed("Something went wrong on our side. Try again in a moment.")
        }
    }
}

/// The shared binder or page, with Save a copy.
private struct SharedItemContent: View {
    let item: SharedItem
    let isOwn: Bool

    @Environment(\.modelContext) private var context
    @Environment(ProStore.self) private var pro
    @Query(filter: #Predicate<Binder> { $0.archivedAt == nil }, sort: \Binder.sortOrder)
    private var binders: [Binder]

    @State private var savedBinder: Binder?
    @State private var savedPage: Page?
    @State private var choosingBinder = false
    @State private var showPaywall = false
    @State private var paywallReason: PaywallView.Reason = .binders

    private var access: BinderAccess { BinderAccess(binders: binders, isPro: pro.isPro) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BindleSpacing.lg) {
                VStack(alignment: .leading, spacing: BindleSpacing.tight) {
                    Text(item.title)
                        .font(BindleFont.screenTitle)
                        .tracking(BindleFont.screenTitleTracking)
                        .foregroundStyle(BindleColor.ink)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("shared.title")
                    Text("Shared by \(item.ownerLabel) · \(item.summary)")
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                    if let description = item.description, !description.isEmpty {
                        Text(description)
                            .font(BindleFont.body)
                            .foregroundStyle(BindleColor.ink)
                            .padding(.top, BindleSpacing.xs)
                    }
                }
                saveSection
                if item.pages.isEmpty {
                    Text("No pages yet.")
                        .font(BindleFont.body)
                        .foregroundStyle(BindleColor.secondaryInk)
                }
                ForEach(item.pages) { page in
                    VStack(alignment: .leading, spacing: BindleSpacing.xs) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(page.title)
                                .font(BindleFont.body(.semibold))
                                .foregroundStyle(BindleColor.ink)
                            Spacer()
                            Text(page.progress.label)
                                .font(BindleFont.meta)
                                .foregroundStyle(BindleColor.secondaryInk)
                        }
                        PagePreview(grid: page.grid)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(BindleSpacing.pageMargin)
        }
        .sheet(isPresented: $choosingBinder) {
            SharedPageBinderPicker(binders: binders.filter { !access.isReadOnly($0) }) { binder in
                choosingBinder = false
                guard let page = item.pages.first else { return }
                if access.canAddPages(to: binder) {
                    savedPage = SharedCopier(context: context).copy(page, from: item, isOwn: isOwn, into: binder)
                } else {
                    openPaywall(.pages)
                }
            } newBinder: { title in
                choosingBinder = false
                guard access.canCreate, let page = item.pages.first else {
                    openPaywall(.binders)
                    return
                }
                let binder = BinderStore(context: context).createBinder(title: title, layout: page.grid.layout)
                savedPage = SharedCopier(context: context).copy(page, from: item, isOwn: isOwn, into: binder)
            }
            // Full height: at half height, with the keyboard up, the first tap
            // on Create was lost.
            .presentationDetents([.large])
        }
        .sheet(isPresented: $showPaywall) { PaywallView(reason: paywallReason) }
    }

    @ViewBuilder
    private var saveSection: some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            if let savedBinder {
                Text("Saved to your binders")
                    .font(BindleFont.body(.semibold))
                    .foregroundStyle(BindleColor.success)
                    .accessibilityIdentifier("shared.saved")
                NavigationLink { BinderDetailView(binder: savedBinder) } label: {
                    Text("Open \(savedBinder.title)").frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle(kind: .plain))
            } else if let savedPage {
                Text("Saved to \(savedPage.binder?.title ?? "your binder")")
                    .font(BindleFont.body(.semibold))
                    .foregroundStyle(BindleColor.success)
                    .accessibilityIdentifier("shared.saved")
                NavigationLink { PageBuilderView(page: savedPage) } label: {
                    Text(isOwn ? "Open the copy" : "Mark cards you own").frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle(kind: .plain))
            } else if !item.pages.isEmpty {
                Button(action: save) {
                    Text(item.kind == .binder ? "Save a copy of this binder" : "Save a copy").frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle())
                .accessibilityIdentifier("shared.save")
                Text(isOwn ? "This is yours, so the copy keeps what you own."
                         : "Every card starts as wanted. Mark the ones you own after saving.")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
            }
        }
    }

    private func save() {
        switch item.kind {
        case .binder:
            guard access.canCreate else {
                openPaywall(.binders)
                return
            }
            savedBinder = SharedCopier(context: context).copyBinder(item, isOwn: isOwn)
        case .page:
            choosingBinder = true
        }
    }

    private func openPaywall(_ reason: PaywallView.Reason) {
        paywallReason = reason
        showPaywall = true
    }
}

/// Where a shared page goes: one of your binders, or a new one.
private struct SharedPageBinderPicker: View {
    let binders: [Binder]
    let choose: (Binder) -> Void
    let newBinder: (String) -> Void

    @State private var title = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Choose a binder") {
                    ForEach(binders) { binder in
                        Button { choose(binder) } label: {
                            LabeledContent(binder.title, value: "\(binder.pages.count) page\(binder.pages.count == 1 ? "" : "s")")
                        }
                        .foregroundStyle(BindleColor.ink)
                        .accessibilityIdentifier("shared.binder.\(binder.title)")
                    }
                    HStack {
                        TextField("New binder", text: $title)
                            .accessibilityIdentifier("shared.newBinder")
                        Button("Create") { newBinder(title) }
                            .buttonStyle(PlainTextButtonStyle(weight: .semibold))
                            .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                            .accessibilityIdentifier("shared.createBinder")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(BindleColor.background)
            .navigationTitle("Save page")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    HeaderTextButton(title: "Cancel") { dismiss() }
                }
                .plainToolbarItem()
            }
        }
    }
}
