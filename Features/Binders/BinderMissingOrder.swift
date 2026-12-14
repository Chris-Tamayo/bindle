extension BinderDetailView {
    /// How the binder's Missing list is sorted.
    enum MissingOrder: String, CaseIterable, Identifiable {
        case set, price
        var id: String { rawValue }
        var title: String { self == .set ? "By set" : "By price" }
    }
}
