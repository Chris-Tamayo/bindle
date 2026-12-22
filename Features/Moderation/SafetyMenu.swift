import SwiftUI

/// "…" menu on someone else's page or profile: report the page, report the
/// collector, or block them (PRD: Moderation, App Store 1.2).
struct SafetyMenu: View {
    let creatorID: UUID
    let creatorUsername: String?
    var pageID: UUID?

    @Environment(AuthService.self) private var auth
    @Environment(\.moderation) private var moderation
    @Environment(\.analytics) private var analytics

    @State private var reporting: ReportTarget?
    @State private var confirmBlock = false
    @State private var resultText: String?

    var body: some View {
        if auth.session?.userID != creatorID {
            Menu {
                if let pageID {
                    Button("Report page", systemImage: "flag") { reporting = .page(pageID) }
                        .accessibilityIdentifier("safety.reportPage")
                }
                Button("Report \(handle)", systemImage: "exclamationmark.bubble") { reporting = .user(creatorID) }
                Button("Block \(handle)", systemImage: "hand.raised", role: .destructive) { confirmBlock = true }
                    .accessibilityIdentifier("safety.block")
            } label: {
                Label("More", systemImage: "ellipsis.circle")
            }
            .accessibilityIdentifier("safety.menu")
            .sheet(item: $reporting) { ReportSheet(target: $0, subject: subject(for: $0)) }
            .confirmationDialog("Block \(handle)?", isPresented: $confirmBlock, titleVisibility: .visible) {
                Button("Block", role: .destructive) { block() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("You won't see their pages, and they can't like or save yours. They aren't told.")
            }
            .alert(resultText ?? "", isPresented: Binding(get: { resultText != nil }, set: { if !$0 { resultText = nil } })) {
                Button("OK") {}
            }
        }
    }

    private var handle: String { creatorUsername.map { "@\($0)" } ?? "this collector" }

    private func subject(for target: ReportTarget) -> String {
        switch target {
        case .page: "this page"
        case .user: handle
        }
    }

    private func block() {
        Task {
            do {
                try await moderation.block(creatorID)
                analytics.track(.userBlocked)
                resultText = "Blocked \(handle). You can unblock in Profile › Blocked collectors."
            } catch {
                resultText = PageSocialModel.message(for: error, doing: "block")
            }
        }
    }
}

extension ReportTarget: Identifiable {}

/// Reason first, optional details, then a plain confirmation.
struct ReportSheet: View {
    let target: ReportTarget
    let subject: String

    @Environment(\.moderation) private var moderation
    @Environment(\.dismiss) private var dismiss
    @Environment(\.analytics) private var analytics

    @State private var reason: ReportReason?
    @State private var details = ""
    @State private var isSending = false
    @State private var sent = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Form {
                if sent {
                    Section {
                        Text("Thanks. We review every report, usually within 24 hours.")
                            .accessibilityIdentifier("report.sent")
                    }
                } else {
                    Section("Why are you reporting \(subject)?") {
                        ForEach(ReportReason.allCases) { option in
                            Button {
                                reason = option
                            } label: {
                                HStack {
                                    Text(option.title).foregroundStyle(BindleColor.ink)
                                    Spacer()
                                    if reason == option { Image(systemName: "checkmark") }
                                }
                            }
                            .accessibilityIdentifier("report.reason.\(option.rawValue)")
                        }
                    }
                    Section("Details (optional)") {
                        TextField("Anything that helps us review it", text: $details, axis: .vertical)
                            .lineLimit(3...6)
                    }
                    if let errorText {
                        Text(errorText).font(BindleFont.meta).foregroundStyle(BindleColor.error)
                    }
                }
            }
            .navigationTitle("Report")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    HeaderTextButton(title: sent ? "Done" : "Cancel") { dismiss() }
                }
                .plainToolbarItem()
                if !sent {
                    ToolbarItem(placement: .confirmationAction) {
                        HeaderTextButton(title: "Send", weight: .semibold) { send() }
                            .disabled(reason == nil || isSending)
                            .accessibilityIdentifier("report.send")
                    }
                    .plainToolbarItem()
                }
            }
        }
    }

    private func send() {
        guard let reason else { return }
        isSending = true
        Task {
            defer { isSending = false }
            do {
                try await moderation.report(target, reason: reason, details: String(details.prefix(500)))
                sent = true
                analytics.track(.reportSubmitted, ["kind": target.kind, "reason": reason.rawValue])
            } catch {
                errorText = PageSocialModel.message(for: error, doing: "send this report")
            }
        }
    }
}
