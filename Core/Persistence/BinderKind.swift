import Foundation

extension Binder {
    /// Made as a master set, so it lists under "Master sets": its first page
    /// is a set page. A set added to a binder that already had pages goes after
    /// them, so that binder stays with your own. The page mark syncs; the
    /// binder's set details don't, so every device sorts it the same way.
    var isMasterSetBinder: Bool { orderedPages.first?.isSetPage ?? false }
}
