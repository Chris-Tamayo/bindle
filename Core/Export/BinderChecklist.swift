import CoreTransferable
import Foundation
import UniformTypeIdentifiers

/// "Export checklist" for a binder: every card, page by page, as CSV that
/// opens in Numbers, Sheets or Excel. Free.
struct BinderChecklist: Equatable, Sendable {
    struct Page: Equatable, Sendable {
        let title: String
        let grid: PageGrid
    }

    let binderTitle: String
    let pages: [Page]
    /// Conditions from the Owned library, per printing.
    var conditions: [String: CardCondition] = [:]

    static let header = ["Page", "Pocket", "Set", "Number", "Name", "Language", "Status", "Condition"]

    /// Every filled pocket, in page and pocket order; empty pockets are left out.
    var rows: [[String]] {
        pages.flatMap { page in
            page.grid.slots.enumerated().compactMap { index, slot -> [String]? in
                guard let card = slot.card else { return nil }
                let place = [page.title, "\(index + 1)", card.setName, card.number, card.name, card.language.rawValue.uppercased()]
                guard slot.state == .owned else { return place + ["Wanted", ""] }
                return place + ["Owned", conditions[card.printingKey]?.short ?? ""]
            }
        }
    }

    var csv: String {
        ([Self.header] + rows).map { $0.map(Self.escape).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }

    /// "Jungle checklist.csv", without characters a file name can't hold.
    var fileName: String {
        let cleaned = binderTitle.components(separatedBy: CharacterSet(charactersIn: "/\\:?*\"<>|")).joined()
            .trimmingCharacters(in: .whitespaces)
        return "\(cleaned.isEmpty ? "Binder" : cleaned) checklist.csv"
    }

    /// RFC 4180: quote a field holding a comma, quote or line break; double its quotes.
    static func escape(_ field: String) -> String {
        guard field.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}

extension BinderChecklist: Transferable {
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .commaSeparatedText) { checklist in
            let url = FileManager.default.temporaryDirectory.appendingPathComponent(checklist.fileName)
            try Data(checklist.csv.utf8).write(to: url, options: .atomic)
            return SentTransferredFile(url)
        }
    }
}
