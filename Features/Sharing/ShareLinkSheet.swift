import SwiftData
import SwiftUI

/// What the owner is sharing: a binder or one page.
enum ShareTarget: Identifiable {
    case binder(Binder)
    case page(Page)

    var id: UUID {
        switch self {
        case .binder(let binder): binder.id
        case .page(let page): page.id
        }
    }

    var kind: ShareKind {
        switch self {
        case .binder: .binder
        case .page: .page
        }
    }

    var title: String {
        switch self {
        case .binder(let binder): binder.title
        case .page(let page): page.title
        }
    }

    /// The first page with cards, for the preview.
    var previewGrid: PageGrid? {
        switch self {
        case .binder(let binder): binder.orderedPages.first { $0.grid.progress.filled > 0 }?.grid
        case .page(let page): page.grid
        }
    }
}

/// Share a binder or page as a link: anyone with it can look, Bindle users can
/// save a copy. Sharing doesn't publish: the link stays out of Discover.
struct ShareLinkSheet: View {
    let target: ShareTarget

    @Environment(AuthService.self) private var auth
    @Environment(SyncEngine.self) private var sync
    @Environment(\.appConfiguration) private var configuration
    @Environment(\.sharing) private var sharing
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var url: URL?
    @State private var isWorking = false
    @State private var errorText: String?
    @State private var copied = false
    @State private var confirmStop = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: BindleSpacing.md) {
                    if let grid = target.previewGrid {
                        PagePreview(grid: grid)
                            .frame(maxWidth: 260)
                            .frame(maxWidth: .infinity)
                    }
                    Text(target.title)
                        .font(BindleFont.title)
                        .tracking(BindleTracking.title)
                        .foregroundStyle(BindleColor.ink)
                    Text(notice)
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                    action
                    if let errorText {
                        Text(errorText)
                            .font(BindleFont.meta)
                            .foregroundStyle(BindleColor.error)
                            .accessibilityIdentifier("share.error")
                    }
                    ShareExports(target: target)
                }
                .padding(BindleSpacing.pageMargin)
            }
            .background(BindleColor.background)
            .navigationTitle(target.kind == .binder ? "Share binder" : "Share page")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    HeaderTextButton(title: "Close") { dismiss() }
                }
                .plainToolbarItem()
            }
            .confirmSheet(isPresented: $confirmStop) {
                ConfirmPrompt(
                    title: "Stop sharing?",
                    message: "The link stops working for everyone. Sharing again makes a new link.",
                    actions: [ConfirmAction("Stop sharing") { stop() }]
                )
            }
            .task(id: auth.session?.userID) {
                // With sync off, opening the sheet doesn't turn it on; the button does.
                if auth.session != nil, !syncIsOff, url == nil, !isWorking { await makeLink() }
            }
        }
    }

    private var notice: String {
        let what = target.kind == .binder ? "this binder's pages" : "this page"
        return """
        Anyone with the link can see \(what), its cards, which ones you own, and your username. \
        It won't show up in Discover or search. Stop sharing to turn the link off.
        """ + (syncIsOff ? " Sharing turns sync back on." : "")
    }

    private var syncIsOff: Bool {
        auth.session.map { !sync.isOn(for: $0.userID) } ?? false
    }

    @ViewBuilder
    private var action: some View {
        if auth.isSigningIn {
            SignInOptionsView(
                title: "Sign in to share",
                subtitle: "Links come from your account, so you can turn them off later." + SignInPromptSheet.localDataNote
            )
        } else if let url {
            VStack(alignment: .leading, spacing: BindleSpacing.row) {
                Text(url.absoluteString)
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.ink)
                    .textSelection(.enabled)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .accessibilityIdentifier("share.url")
                ShareLink(item: url, subject: Text(target.title), message: Text(shareMessage)) {
                    Text("Share link").frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle())
                .accessibilityIdentifier("share.send")
                Button {
                    UIPasteboard.general.url = url
                    copied = true
                } label: {
                    Text(copied ? "Copied" : "Copy link").frame(maxWidth: .infinity)
                }
                .buttonStyle(PillButtonStyle(kind: .secondary))
                .accessibilityIdentifier("share.copy")
                Button("Stop sharing") { confirmStop = true }
                    .buttonStyle(InlineLinkButtonStyle())
                    .disabled(isWorking)
                    .accessibilityIdentifier("share.stop")
            }
        } else if isWorking {
            HStack(spacing: BindleSpacing.xs) {
                ProgressView()
                Text("Making a link…")
                    .font(BindleFont.meta)
                    .foregroundStyle(BindleColor.secondaryInk)
            }
        } else {
            Button { Task { await makeLink() } } label: {
                Text(syncIsOff ? "Turn on sync and share" : "Try again").frame(maxWidth: .infinity)
            }
                .buttonStyle(PillButtonStyle(kind: .selected))
        }
    }

    private var shareMessage: String {
        "\(target.title) on \(AppBrand.name)"
    }

    private func makeLink() async {
        guard let session = auth.session else { return }
        isWorking = true
        errorText = nil
        defer { isWorking = false }
        do {
            // The server needs the binder or page before it can link to it,
            // so sharing turns sync on for this account, like publishing.
            if let http = configuration.supabaseHTTP {
                try await sync.syncToShare(
                    user: session.userID,
                    remote: SupabaseSyncRemote(http: http, auth: auth, user: session.userID),
                    context: context
                )
            }
            url = try await sharing.link(for: target.kind, id: target.id)
        } catch SupabaseError.message(let message) {
            errorText = message
        } catch SupabaseError.offline {
            errorText = "You're offline. Sharing needs a connection."
        } catch {
            errorText = "Couldn't make a link right now. Try again."
        }
    }

    private func stop() {
        isWorking = true
        errorText = nil
        Task {
            defer { isWorking = false }
            do {
                try await sharing.stopSharing(target.kind, id: target.id)
                dismiss()
            } catch SupabaseError.offline {
                errorText = "You're offline. Try again with a connection."
            } catch {
                errorText = "Couldn't stop sharing right now. Try again."
            }
        }
    }
}

/// The header's share button, which opens `ShareLinkSheet` for its target.
struct ShareToolbarItem: ToolbarContent {
    let title: String
    let identifier: String
    let target: ShareTarget

    var body: some ToolbarContent {
        ToolbarItem(placement: .primaryAction) {
            ShareHeaderButton(title: title, target: target)
                .accessibilityIdentifier(identifier)
        }
        .plainToolbarItem()
    }
}

private struct ShareHeaderButton: View {
    let title: String
    let target: ShareTarget
    @State private var isSharing = false

    var body: some View {
        HeaderIconButton(title, systemImage: "square.and.arrow.up") { isSharing = true }
            .sheet(isPresented: $isSharing) { ShareLinkSheet(target: target) }
    }
}
