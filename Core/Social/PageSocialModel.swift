import Foundation
import Observation
import SwiftData

/// Like and save state for one public page, with optimistic likes.
@MainActor
@Observable
final class PageSocialModel {
    let page: PublicPage
    private(set) var liked = false
    private(set) var likeCount: Int
    private(set) var saved = false
    private(set) var saveCount: Int
    private(set) var isLiking = false
    var errorText: String?

    private let social: any SocialService

    init(page: PublicPage, social: any SocialService) {
        self.page = page
        self.social = social
        likeCount = page.likeCount
        saveCount = page.saveCount
    }

    /// Loads whether the signed-in user already liked or saved this page.
    func load() async {
        guard let reactions = try? await social.reactions(for: [page.id]) else { return }
        liked = reactions.liked.contains(page.id)
        saved = reactions.saved.contains(page.id)
    }

    func toggleLike() async {
        guard !isLiking else { return }
        let want = !liked
        let before = (liked, likeCount)
        liked = want
        likeCount = max(0, likeCount + (want ? 1 : -1))
        isLiking = true
        defer { isLiking = false }
        do {
            let result = try await social.like(page.id, liked: want)
            liked = result.liked
            likeCount = result.likeCount
            errorText = nil
            // A liked page's cards count toward the feed's personal share.
            if result.liked { InterestLog.standard.recordLike(of: page.grid.cards) }
        } catch {
            (liked, likeCount) = before
            errorText = Self.message(for: error, doing: "like this page")
        }
    }

    func recordSave(_ result: SaveResult) {
        saved = true
        saveCount = result.saveCount
    }

    static func message(for error: Error, doing action: String) -> String {
        switch error {
        case SupabaseError.message(let text): text
        case SupabaseError.offline: "You're offline. Connect to \(action)."
        default: "Couldn't \(action) right now. Try again."
        }
    }
}

/// Puts a public page into one of the user's binders (PRD: Copy flow).
@MainActor
struct PageSaver {
    let context: ModelContext
    let social: any SocialService

    struct Outcome {
        let page: Page
        /// Nil for your own page: that's a duplicate, not a public save.
        let result: SaveResult?
    }

    func save(_ source: PublicPage, into binder: Binder, isOwnPage: Bool) async throws -> Outcome {
        let order = (binder.pages.map(\.sortOrder).max() ?? -1) + 1
        // Pages follow their binder's size; cards that don't fit go to the bank.
        let binderSize = binder.pages.isEmpty ? nil : binder.pageLayout
        if isOwnPage {
            let copy = Page(title: source.title, layout: source.grid.layout, sortOrder: order)
            copy.tags = source.tags
            copy.grid = source.grid.duplicated()
            if let binderSize { copy.resize(to: binderSize) }
            context.insert(copy)
            copy.binder = binder
            BinderStore(context: context).persist()
            return Outcome(page: copy, result: nil)
        }

        let copyID = UUID()
        let result = try await social.save(source.id, copyID: copyID, into: binder.payload)
        let copy = Page(title: result.page.title)
        copy.id = copyID
        context.insert(copy)
        copy.apply(result.page, binder: binder)
        // The server made the copy; keep local order and queue that one change.
        if copy.sortOrder != order {
            copy.sortOrder = order
            copy.touch()
        }
        if let binderSize, copy.grid.layout != binderSize, copy.resize(to: binderSize) { copy.touch() }
        BinderStore(context: context).persist()
        return Outcome(page: copy, result: result)
    }
}
