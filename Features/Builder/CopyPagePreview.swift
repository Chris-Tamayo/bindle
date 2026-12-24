import SwiftData
import SwiftUI

/// A design up close, then "Use this page" to fill the blank page with it.
/// Someone else's page needs an account, a username and a binder, so those
/// are asked for here, only when they're missing.
struct CopyPagePreview: View {
    let design: PageDesign
    let page: Page
    let done: () -> Void

    @Environment(AuthService.self) private var auth
    @Environment(SyncEngine.self) private var sync
    @Environment(\.social) private var social
    @Environment(\.modelContext) private var context
    @Environment(\.analytics) private var analytics
    @Query(filter: #Predicate<Binder> { $0.archivedAt == nil }, sort: \Binder.sortOrder)
    private var binders: [Binder]
    @Query(filter: #Predicate<OwnedCard> { $0.isOwned == true }) private var ownedCards: [OwnedCard]

    @State private var isWorking = false
    @State private var errorText: String?
    @State private var isSigningIn = false
    @State private var isChoosingUsername = false
    @State private var isChoosingBinder = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BindleSpacing.md) {
                preview
                    .frame(maxWidth: 420)
                    .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
                    Text(design.title)
                        .font(BindleFont.title)
                        .foregroundStyle(BindleColor.ink)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(notes, id: \.self) { note in
                        Text(note)
                            .font(BindleFont.meta)
                            .foregroundStyle(BindleColor.secondaryInk)
                    }
                    if let errorText {
                        Text(errorText).font(BindleFont.meta).foregroundStyle(BindleColor.error)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(BindleSpacing.pageMargin)
        }
        .background(BindleColor.background)
        .navigationBarTitleDisplayMode(.inline)
        .plainBackButton()
        .safeAreaInset(edge: .bottom) {
            Button { use() } label: {
                Text(isWorking ? "Copying…" : "Use this page").frame(maxWidth: .infinity)
            }
            .buttonStyle(PillButtonStyle())
            .disabled(isWorking)
            .accessibilityIdentifier("copyPage.use")
            .padding(.horizontal, BindleSpacing.pageMargin)
            .padding(.vertical, BindleSpacing.xs)
            .background(BindleColor.background)
        }
        .interactiveDismissDisabled(isWorking)
        .task {
            if auth.session != nil, auth.profile == nil { try? await auth.loadProfile() }
        }
        .sheet(isPresented: $isSigningIn, onDismiss: { if auth.session != nil { use() } }, content: {
            SignInPromptSheet(message: "Sign in to copy this page." + SignInPromptSheet.localDataNote)
        })
        .sheet(isPresented: $isChoosingUsername) { UsernameView() }
        .confirmSheet(isPresented: $isChoosingBinder) { binderPrompt }
    }

    @ViewBuilder
    private var preview: some View {
        switch design {
        case .mine(let original): PagePreview(grid: original.grid)
        case .shared(let source): PublicPagePreview(grid: source.grid)
        }
    }

    private var isOwn: Bool {
        guard case .shared(let source) = design else { return true }
        return auth.session?.userID == source.creatorId
    }

    private var notes: [String] {
        var notes: [String] = []
        if case .shared(let source) = design { notes.append(source.creatorLabel) }
        if !isOwn { notes.append(AlreadyOwned.note(for: [design.grid], owning: OwnedSet(ownedCards))) }
        // A page outside a binder takes the design's size instead.
        if page.binder != nil {
            let size = page.grid.layout
            let extra = design.grid.cardsRemoved(changingTo: size).count
            if extra > 0 {
                notes.append("\(extra) card\(extra == 1 ? "" : "s") won't fit on this \(size.title) page and will go to the card bank.")
            }
        }
        return notes
    }

    private var binderPrompt: ConfirmPrompt {
        ConfirmPrompt(
            title: "Which binder?",
            message: "Pages copied from other collectors go in a binder. This one takes the binder's page size, "
                + "and cards that don't fit go to its card bank.",
            actions: AddToPageRules.binders(binders).map { binder in ConfirmAction(binder.title) { copy(into: binder) } }
                + [ConfirmAction("New binder") { copyIntoNewBinder() }],
            style: .list
        )
    }

    // MARK: Copying

    private func use() {
        errorText = nil
        if case .mine(let original) = design {
            PageSaver(context: context, social: social).fill(page, withCopyOf: original)
            done()
        } else if auth.session == nil {
            isSigningIn = true
        } else if !isOwn, auth.needsUsername {
            isChoosingUsername = true
        } else if !isOwn, page.binder == nil {
            isChoosingBinder = true
        } else {
            copy(into: nil)
        }
    }

    private func copyIntoNewBinder() {
        let binder = BinderStore(context: context).createBinder(title: "My binder", layout: design.grid.layout)
        analytics.track(.binderCreated, ["from": "copy_page"])
        copy(into: binder, isNew: true)
    }

    private func copy(into binder: Binder?, isNew: Bool = false) {
        guard case .shared(let source) = design, !isWorking else { return }
        let isOwn = isOwn
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                // The server makes the copy, in a binder this account owns.
                if !isOwn, let user = auth.session?.userID {
                    try sync.checkBindersBelong(to: user, context: context)
                }
                let result = try await PageSaver(context: context, social: social)
                    .fill(page, with: source, isOwnPage: isOwn, movingInto: binder)
                if let result {
                    analytics.track(.pageSaved, ["pageId": source.id.uuidString, "counted": "\(result.counted)"])
                }
                done()
            } catch {
                if isNew, let binder { BinderStore(context: context).delete(binder) }
                errorText = PageSocialModel.message(for: error, doing: "copy this page")
            }
        }
    }
}
