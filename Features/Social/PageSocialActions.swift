import SwiftUI

/// Like and Save for a public page. Signed-out users are asked to sign in
/// and the action resumes afterwards (PRD: Copy flow, step 2).
struct PageSocialActions: View {
    enum Style { case feed, detail }

    let page: PublicPage
    var style: Style = .detail

    @Environment(AuthService.self) private var auth
    @Environment(\.social) private var social
    @Environment(\.analytics) private var analytics
    @State private var model: PageSocialModel?
    @State private var pending: Action?
    @State private var signInPrompt: Action?
    @State private var showSave = false

    private enum Action: Identifiable {
        case like, save
        var id: Self { self }
    }

    private var isOwnPage: Bool { auth.session?.userID == page.creatorId }

    var body: some View {
        Group {
            if let model {
                switch style {
                case .feed: feedButtons(model)
                case .detail: detailButtons(model)
                }
            } else {
                // An empty Group never appears, so onAppear (which makes the
                // model) would never run. Hold the space until it does.
                Color.clear.frame(width: BindleMetrics.minTapTarget, height: BindleMetrics.minTapTarget)
            }
        }
        .onAppear {
            if model == nil { model = PageSocialModel(page: page, social: social) }
        }
        .task(id: auth.session?.userID) {
            if auth.session != nil { await model?.load() }
        }
        .onChange(of: auth.session?.userID) { _, user in
            if user != nil, pending != nil { signInPrompt = nil }
        }
        .sheet(item: $signInPrompt, onDismiss: resume) { action in
            // The action comes in with the sheet: reading `pending` here would
            // see a stale value, because body never reads it.
            SignInPromptSheet(message: (action == .save ? "Sign in to save this page." : "Sign in to like this page.")
                + SignInPromptSheet.localDataNote)
        }
        .sheet(isPresented: $showSave) {
            if let model { SaveToBinderSheet(model: model, isOwnPage: isOwnPage) }
        }
    }

    // MARK: Layouts

    private func feedButtons(_ model: PageSocialModel) -> some View {
        VStack(spacing: BindleSpacing.md) {
            if !isOwnPage {
                iconButton(model.liked ? "heart.fill" : "heart", count: model.likeCount,
                           label: model.liked ? "Unlike" : "Like") { request(.like) }
                    .accessibilityIdentifier("page.like")
            }
            iconButton(model.saved ? "bookmark.fill" : "bookmark", count: model.saveCount,
                       label: isOwnPage ? "Duplicate" : "Save") { request(.save) }
                .accessibilityIdentifier("page.save")
        }
    }

    private func detailButtons(_ model: PageSocialModel) -> some View {
        VStack(alignment: .leading, spacing: BindleSpacing.xs) {
            HStack(spacing: BindleSpacing.sm) {
                Button { request(.save) } label: {
                    Label(isOwnPage ? "Duplicate" : (model.saved ? "Save again" : "Save"),
                          systemImage: model.saved ? "bookmark.fill" : "bookmark")
                }
                .buttonStyle(PillButtonStyle())
                .accessibilityIdentifier("page.save")
                if !isOwnPage {
                    Button { request(.like) } label: {
                        Label("\(model.likeCount)", systemImage: model.liked ? "heart.fill" : "heart")
                            .monospacedDigit()
                    }
                    .buttonStyle(PillButtonStyle(kind: .secondary))
                    .accessibilityLabel(model.liked ? "Unlike, \(model.likeCount) likes" : "Like, \(model.likeCount) likes")
                    .accessibilityIdentifier("page.like")
                }
            }
            if let error = model.errorText {
                Text(error).font(BindleFont.meta).foregroundStyle(BindleColor.ink)
            }
        }
    }

    private func iconButton(_ symbol: String, count: Int, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: symbol).font(.title3)
                Text("\(count)").font(BindleFont.meta.monospacedDigit())
            }
            .frame(minWidth: BindleMetrics.minTapTarget, minHeight: BindleMetrics.minTapTarget)
        }
        .foregroundStyle(BindleColor.ink)
        .accessibilityLabel("\(label), \(count)")
    }

    // MARK: Actions

    private func request(_ action: Action) {
        guard auth.session != nil else {
            pending = action
            signInPrompt = action
            return
        }
        perform(action)
    }

    private func resume() {
        guard let action = pending, auth.session != nil else {
            pending = nil
            return
        }
        pending = nil
        perform(action)
    }

    private func perform(_ action: Action) {
        switch action {
        case .like:
            Task {
                guard let model else { return }
                await model.toggleLike()
                if model.liked, model.errorText == nil { analytics.track(.pageLiked, ["pageId": model.page.id.uuidString]) }
            }
        case .save: showSave = true
        }
    }
}

/// Sign in with Apple, asked only when an action needs an account.
struct SignInPromptSheet: View {
    /// What happens to guest data (PRD v1.4 L), said at every sign-in prompt.
    static let localDataNote = " Your binders on this iPhone are kept, and you choose whether to upload them. Nothing is overwritten."
    let message: String
    @Environment(AuthService.self) private var auth
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: BindleSpacing.md) {
                Text(message)
                    .font(BindleFont.body)
                    .foregroundStyle(BindleColor.ink)
                SignInWithAppleButtonView()
                Spacer()
            }
            .padding(BindleSpacing.pageMargin)
            .background(BindleColor.background)
            .navigationTitle("Sign in")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Not now") { dismiss() } }
            }
        }
        .presentationDetents([.medium])
    }
}
