import SwiftUI

/// Opens someone's public binder: its public pages only (owner, 2026-12-15).
struct PublicBinderRoute: Hashable {
    let id: UUID
}

/// A public binder in a list: first page, title, "@ash · 4 pages".
struct PublicBinderRow: View {
    let binder: PublicBinder

    var body: some View {
        HStack(spacing: BindleSpacing.sm) {
            Group {
                if let cover = binder.cover {
                    PublicPagePreview(grid: cover)
                } else {
                    GridMark(size: 44)
                }
            }
            .frame(width: 56)
            VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
                Text(binder.title)
                    .font(BindleFont.body(.semibold))
                    .foregroundStyle(BindleColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(binder.subtitle)
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, BindleSpacing.xxs)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Someone's public binder on its own screen: who made it, Save, and its
/// public pages in binder order.
struct PublicBinderView: View {
    let id: UUID

    @Environment(\.discovery) private var discovery
    @Environment(\.social) private var social
    @Environment(\.analytics) private var analytics
    @Environment(AuthService.self) private var auth
    @State private var binder: PublicBinder?
    @State private var failed = false
    @State private var saved = false
    @State private var isSaving = false
    @State private var errorText: String?
    @State private var showSignIn = false
    @State private var saveAfterSignIn = false

    private var isOwnBinder: Bool { binder != nil && auth.session?.userID == binder?.creatorId }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BindleSpacing.md) {
                if let binder {
                    header(binder)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: BindleSpacing.sm), GridItem(.flexible())],
                              spacing: BindleSpacing.md) {
                        ForEach(binder.pages ?? []) { page in
                            NavigationLink(value: page) { PublicPageCell(page: page) }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("publicBinder.page.\(page.title)")
                        }
                    }
                } else if failed {
                    EmptyStateView(title: "Binder unavailable", message: "This binder isn't public right now.")
                } else {
                    VStack(alignment: .leading, spacing: BindleSpacing.sm) {
                        SkeletonBlock(width: 160, height: 14)
                        SkeletonPageGrid()
                    }
                }
            }
            .padding(BindleSpacing.pageMargin)
        }
        .background(BindleColor.background)
        .navigationBarTitleDisplayMode(.inline)
        .plainBackButton()
        .sheet(isPresented: $showSignIn, onDismiss: resumeSave) {
            SignInPromptSheet(message: "Sign in to save this binder." + SignInPromptSheet.localDataNote)
        }
        .task(id: auth.session?.userID) { await load() }
    }

    private func header(_ binder: PublicBinder) -> some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            Text(binder.title)
                .font(BindleFont.largeTitle)
                .tracking(BindleTracking.largeTitle)
                .foregroundStyle(BindleColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("publicBinder.title")
            if let username = binder.creatorUsername {
                NavigationLink(value: CreatorRoute(username: username)) {
                    Text("@\(username)").font(BindleFont.body)
                }
                .accessibilityIdentifier("publicBinder.creator")
            } else {
                Text(binder.creatorLabel).font(BindleFont.body).foregroundStyle(BindleColor.secondaryInk)
            }
            if !binder.description.isEmpty {
                Text(binder.description)
                    .font(BindleFont.body)
                    .foregroundStyle(BindleColor.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("\(binder.pageCount) public page\(binder.pageCount == 1 ? "" : "s")")
                .font(BindleFont.meta.monospacedDigit())
                .foregroundStyle(BindleColor.secondaryInk)
            if !isOwnBinder {
                Button { requestSave() } label: {
                    Label(saved ? "Saved" : "Save binder", systemImage: saved ? "bookmark.fill" : "bookmark")
                }
                .buttonStyle(PillButtonStyle(kind: saved ? .secondary : .primary))
                .disabled(isSaving)
                .accessibilityLabel(saved ? "Saved, tap to unsave" : "Save binder")
                .accessibilityIdentifier("publicBinder.save")
                .padding(.top, BindleSpacing.xxs)
            }
            if let errorText {
                Text(errorText).font(BindleFont.meta).foregroundStyle(BindleColor.error)
            }
        }
    }

    private func load() async {
        do {
            binder = try await discovery.binder(id)
            failed = binder == nil
            if let binder, let isSaved = binder.saved, !isSaving { saved = isSaved }
        } catch {
            if binder == nil { failed = true }
        }
    }

    private func requestSave() {
        guard auth.session != nil else {
            saveAfterSignIn = true
            showSignIn = true
            return
        }
        Task { await toggleSave() }
    }

    private func resumeSave() {
        guard saveAfterSignIn else { return }
        saveAfterSignIn = false
        if auth.session != nil { Task { await toggleSave() } }
    }

    private func toggleSave() async {
        guard !isSaving else { return }
        let want = !saved
        saved = want
        isSaving = true
        defer { isSaving = false }
        do {
            saved = try await social.bookmarkBinder(id, saved: want)
            errorText = nil
            if saved { analytics.track(.binderBookmarked, ["binderId": id.uuidString]) }
        } catch {
            saved = !want
            errorText = PageSocialModel.message(for: error, doing: want ? "save this binder" : "unsave this binder")
        }
    }
}
