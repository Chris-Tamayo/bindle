import SwiftUI

/// A folder on the Binders tab: tap to open or close it; touch and hold to
/// rename or delete it.
struct FolderHeaderRow: View {
    let folder: BinderFolder
    let count: Int
    let isOpen: Bool
    /// False while searching, when every folder with a match stays open.
    let canCollapse: Bool
    let toggle: () -> Void
    let rename: () -> Void
    let delete: () -> Void

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: BindleSpacing.sm) {
                Image(systemName: isOpen ? "folder" : "folder.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(BindleColor.ink)
                    .frame(width: 56)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: BindleSpacing.xxs) {
                    Text(folder.name)
                        .font(BindleFont.body(.semibold))
                        .foregroundStyle(BindleColor.ink)
                    Text(BinderFolderLayout.countLabel(count))
                        .font(BindleFont.meta)
                        .foregroundStyle(BindleColor.secondaryInk)
                }
                Spacer(minLength: 0)
                if canCollapse {
                    Image(systemName: "chevron.down")
                        .font(BindleIcon.disclosure)
                        .foregroundStyle(BindleColor.secondaryInk)
                        .rotationEffect(.degrees(isOpen ? 0 : -90))
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, BindleSpacing.xxs)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!canCollapse)
        .bindleRow()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(folder.name) folder, \(BinderFolderLayout.countLabel(count))")
        .accessibilityValue(isOpen ? "Open" : "Closed")
        .accessibilityHint(canCollapse ? (isOpen ? "Hides its binders" : "Shows its binders") : "")
        .accessibilityIdentifier("folder.\(folder.name)")
        .contextMenu {
            Button("Rename folder", systemImage: "pencil", action: rename)
            Button("Delete folder", systemImage: "trash", role: .destructive, action: delete)
        }
    }
}

/// "Move to folder" in a binder's menu: each folder, a new one (Pro), or out of its folder.
struct MoveToFolderMenu: View {
    let binder: Binder
    let folders: [BinderFolder]
    let canCreate: Bool
    let move: (BinderFolder?) -> Void
    let newFolder: () -> Void

    var body: some View {
        Menu {
            ForEach(folders) { folder in
                Button(folder.name) { move(folder) }
                    .disabled(binder.folder?.id == folder.id)
            }
            if canCreate {
                Button("New folder…", systemImage: "folder.badge.plus", action: newFolder)
            }
            if binder.folder != nil {
                Button("Remove from folder", systemImage: "folder.badge.minus") { move(nil) }
            }
        } label: {
            Label("Move to folder", systemImage: "folder")
        }
    }
}

/// New, rename and delete for folders. Deleting a folder keeps its binders.
struct FolderDialogs: ViewModifier {
    @Binding var isNaming: Bool
    @Binding var draft: String
    @Binding var renaming: BinderFolder?
    @Binding var deleting: BinderFolder?
    let create: () -> Void

    @Environment(\.modelContext) private var context

    func body(content: Content) -> some View {
        content
            .alert("New folder", isPresented: $isNaming) {
                TextField("Folder name", text: $draft)
                    .accessibilityIdentifier("folder.nameField")
                Button("Create", action: create)
                Button("Cancel", role: .cancel) {}
            }
            .alert("Rename folder", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("Folder name", text: $draft)
                Button("Save") {
                    if let renaming { BinderStore(context: context).rename(renaming, to: draft) }
                }
                Button("Cancel", role: .cancel) {}
            }
            .confirmationDialog(
                "Delete \u{201C}\(deleting?.name ?? "")\u{201D}?",
                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                titleVisibility: .visible,
                presenting: deleting
            ) { folder in
                Button("Delete folder", role: .destructive) { BinderStore(context: context).delete(folder) }
                Button("Cancel", role: .cancel) {}
            } message: { folder in
                Text(folder.binders.isEmpty ? "The folder is empty."
                     : "Its \(BinderFolderLayout.countLabel(folder.binders.count)) stay, outside any folder.")
            }
    }
}
