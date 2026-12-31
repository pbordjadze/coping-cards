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
    /// The tape along its top, when it doesn't match a card. Nothing leaves it plain.
    var tape: Tape.Pattern? = .waves
    /// Where it is found, when someone has said; see `sort`.
    var material: Genre?
    var made = Date.now
    var changed = Date.now

    var name: String { title.isEmpty ? "Untitled handout" : title }
    /// What was said, or what it looks like: something to fill in, or something to read.
    var sort: Genre { material ?? (blocks.contains { [.lines, .scale, .table, .checks].contains($0.kind) } ? .worksheets : .reading) }

    /// The same page as a new one, its pictures copied beside it.
    @MainActor func copied() -> Handout {
        var copy = self
        copy.id = UUID()
        copy.made = .now
        for i in copy.blocks.indices {
            let old = copy.blocks[i].id
            copy.blocks[i].id = UUID()
            Papers.copyPicture(old, copy.blocks[i].id)
        }
        return copy
    }
}

/// The types of material, in the order they are offered.
enum Genre: String, Codable, CaseIterable, Identifiable {
    case cards = "Coping cards", worksheets = "Worksheets", checkIns = "Check-ins", reading = "To read and keep"
    var id: String { rawValue }
}

/// One thing on a page, in the order it is read.
struct Block: Codable, Identifiable, Equatable {
    enum Kind: String, Codable, CaseIterable {
        case heading = "Heading", words = "Text", bullets = "List", checks = "Checklist"
        case lines = "Lines to write on", scale = "0 to 10 scale", table = "Table", card = "Card", picture = "Picture", drawing = "Drawing"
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
            case .picture: "photo"
            case .drawing: "pencil.and.scribble"
            }
        }
        /// Whether it has rows a person can add to.
        var hasRows: Bool { self == .lines || self == .table }
        /// Whether it is a picture, which can be made smaller.
        var isPicture: Bool { self == .card || self == .picture || self == .drawing }
    }

    var id = UUID()
    var kind: Kind
    /// The words, the question above the lines or scale, or nothing.
    var text = ""
    /// What to write there, shown only while the page is being made.
    var hint: String?
    /// A list's items, a table's headings, or the words at a scale's two ends.
    var items: [String] = []
    /// What a table's rows are called, where they have names.
    var names: [String] = []
    /// Lines to write on, or empty rows in a table.
    var rows = 0
    var card: UUID?
    /// How much of the page's width a picture takes.
    var width = Width.large

    enum Width: Double, Codable, CaseIterable { case small = 0.34, medium = 0.6, large = 1 }

    static func blank(_ kind: Kind) -> Block {
        switch kind {
        case .bullets, .checks: Block(kind: kind, items: [""])
        case .lines: Block(kind: kind, rows: 3)
        case .scale: Block(kind: kind, items: ["Not at all", "Completely"])
        case .table: Block(kind: kind, items: ["", ""], rows: 3)
        case .heading, .words, .card, .picture, .drawing: Block(kind: kind)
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

/// A named collection of cards and handouts to work from: this app's own templates, ones a therapist gathers, and
/// ones they are sent. New kinds of pack need only new optional fields here, which older ones simply lack.
struct Pack: Codable, Identifiable, Equatable {
    var id = UUID()
    var name = ""
    /// Who made it, as they sign their handouts.
    var by = ""
    var pages: [Client.Page] = []
}

/// Handouts and clients on disk, in the app's own folder: unlike cards, no widget needs them.
@MainActor enum Papers {
    /// What was read, or wasn't there yet. Anything else is never written over.
    private static var opened: Set<String> = []
    private struct Locked: LocalizedError { var errorDescription: String? { "Unlock the iPhone, then open the app again." } }

    /// A block's picture, its clear parts kept: art made in another app usually comes as a PNG with no background.
    static func picture(_ block: UUID) -> URL { folder.appending(path: "\(block.uuidString).png") }
    /// The strokes behind a drawing, so it can be drawn on again.
    static func strokes(_ block: UUID) -> URL { folder.appending(path: "\(block.uuidString).drawing") }
    private static let folder: URL = {
        let at = URL.applicationSupportDirectory.appending(path: "Pictures", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: at, withIntermediateDirectories: true)
        return at
    }()

    static func copyPicture(_ from: UUID, _ to: UUID) {
        for f in [picture, strokes] { try? FileManager.default.copyItem(at: f(from), to: f(to)) }
    }

    /// Lets go of a deleted handout's pictures: only those, by name, so a list that couldn't be read never costs one.
    static func drop(_ blocks: [Block]) {
        for b in blocks where b.kind == .picture || b.kind == .drawing { for f in [picture, strokes] { try? FileManager.default.removeItem(at: f(b.id)) } }
    }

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
