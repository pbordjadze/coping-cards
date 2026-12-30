import CardKit
import Foundation

/// A page a therapist types: something to read, or a worksheet with room to write.
struct Handout: Codable, Identifiable, Equatable {
    enum Letters: String, Codable, CaseIterable { case serif = "Book", plain = "Plain", rounded = "Soft" }

    var id = UUID()
    var title = ""
    var blocks: [Block] = []
    var letters = Letters.serif
    /// Larger type, for eyes that want it.
    var large = false
    /// The card it borrows its trim, picture and colour from.
    var dress: UUID?
    var made = Date.now
    var changed = Date.now

    var name: String { title.isEmpty ? "Untitled handout" : title }
}

/// One thing on a page, in the order it is read.
struct Block: Codable, Identifiable, Equatable {
    enum Kind: String, Codable, CaseIterable {
        case heading = "Heading", words = "Text", bullets = "List", checks = "Checklist"
        case lines = "Lines to write on", scale = "0 to 10 scale", table = "Table", card = "Card"
        var icon: String {
            switch self {
            case .heading: "textformat.size"
            case .words: "text.alignleft"
            case .bullets: "list.bullet"
            case .checks: "checklist"
            case .lines: "pencil.line"
            case .scale: "slider.horizontal.below.rectangle"
            case .table: "tablecells"
            case .card: "rectangle.portrait.on.rectangle.portrait"
            }
        }
        /// Whether it has rows a person can add to.
        var hasRows: Bool { self == .lines || self == .table }
    }

    var id = UUID()
    var kind: Kind
    /// The words, the question above the lines or scale, or nothing.
    var text = ""
    /// A list's items, a table's headings, or the words at a scale's two ends.
    var items: [String] = []
    /// Lines to write on, or empty rows in a table.
    var rows = 0
    var card: UUID?

    static func blank(_ kind: Kind) -> Block {
        switch kind {
        case .bullets, .checks: Block(kind: kind, items: [""])
        case .lines: Block(kind: kind, rows: 3)
        case .scale: Block(kind: kind, items: ["Not at all", "Completely"])
        case .table: Block(kind: kind, items: ["", ""], rows: 3)
        case .heading, .words, .card: Block(kind: kind)
        }
    }
}

/// A set of cards and handouts put together for one person.
struct Client: Codable, Identifiable, Equatable {
    enum Page: Codable, Hashable {
        case card(UUID), handout(UUID)
        var id: UUID { switch self { case .card(let id), .handout(let id): id } }
    }
    var id = UUID()
    var name = ""
    var pages: [Page] = []
}

/// Handouts and clients on disk, in the app's own folder: unlike cards, no widget needs them.
@MainActor enum Papers {
    /// What was read, or wasn't there yet. Anything else is never written over.
    private static var opened: Set<String> = []
    private struct Locked: LocalizedError { var errorDescription: String? { "Unlock the iPhone, then open the app again." } }

    private static func file(_ name: String) -> URL { URL.applicationSupportDirectory.appending(path: "\(name).json") }

    static func read<T: Decodable>(_ name: String) -> [T] {
        guard FileManager.default.fileExists(atPath: file(name).path) else { opened.insert(name); return [] }
        guard let data = try? Data(contentsOf: file(name)) else { return [] }
        opened.insert(name)
        if let all = try? JSONDecoder().decode([T].self, from: data) { return all }
        // never write over what can't be read: set it aside
        try? FileManager.default.moveItem(at: file(name), to: file("\(name)-unreadable-\(Int(Date.now.timeIntervalSince1970))"))
        return []
    }

    static func write<T: Encodable>(_ all: [T], _ name: String) throws {
        guard opened.contains(name) else { throw Locked() }
        try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        // unreadable while the phone is locked: it can name clients
        try JSONEncoder().encode(all).write(to: file(name), options: [.atomic, .completeFileProtection])
    }
}
