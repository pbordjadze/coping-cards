import CardKit
import Foundation

/// A page a therapist types: something to read, or a worksheet with room to write.
struct Handout: Codable, Identifiable, Equatable {
    enum Letters: String, Codable, CaseIterable { case serif = "Book", plain = "Plain", rounded = "Soft" }

    var id = UUID()
    var title = ""
    var blocks: [Block] = []
    var letters = Letters.serif
    /// The font of its words, when it isn't one of those three, and of its title and headings, when that differs. A new page
    /// starts in Avenir; one kept from before that says nothing here, and stays in the letters it was made with.
    var face: String? = "Avenir"
    var titleFace: String?
    /// Its main colour, when it isn't the tape's or the card's.
    var color: Tint?
    var centered: Bool?
    /// Larger type, for eyes that want it.
    var large = false
    /// The card it borrows its trim, picture and colour from.
    var dress: UUID?
    /// The look it wears, by name; see `PageLook`.
    var look: String?
    /// The tape along its top, when it doesn't match a card. Nothing leaves it plain.
    var tape: Tape.Pattern? = .moonlight
    /// Where it is found, when someone has said; see `sort`.
    var material: Genre?
    /// A copy made to be written on, so its blank stays blank; writing on it again goes on with this one.
    var filling: Bool?
    var made = Date.now
    var changed = Date.now

    var name: String { title.isEmpty ? "Untitled handout" : title }
    /// What was said, or what it looks like: something to fill in, or something to read.
    var sort: Genre { material ?? (blocks.contains { [.lines, .scale, .table, .checks, .blanks, .diagram].contains($0.kind) } ? .worksheets : .reading) }

    /// The words' font as one name, whichever way it was chosen.
    var text: String? {
        get { face ?? letters.rawValue }
        set {
            if let plain = newValue.flatMap({ Letters(rawValue: $0) }) { letters = plain; face = nil } else { face = newValue }
        }
    }

    /// A piece's turn among the others, for the looks that change colour down the page. Headings count only headings.
    func turn(_ i: Int) -> Int { i < blocks.count && blocks[i].kind == .heading ? blocks[..<i].count { $0.kind == .heading } : i * 2 }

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

extension Handout {
    /// Whether it asks for something to be written or chosen on it.
    var fillable: Bool { filling == true || blocks.contains { $0.kind == .scale || $0.kind == .diagram || !$0.blanks.isEmpty } }

    /// A copy to write on.
    @MainActor func toFill() -> Handout { var h = copied(); h.filling = true; return h }
}

/// The types of material, in the order they are offered.
enum Genre: String, Codable, CaseIterable, Identifiable {
    case cards = "Coping cards", worksheets = "Worksheets", checkIns = "Check-ins", reading = "To read and keep"
    var id: String { rawValue }
}

/// One thing on a page, in the order it is read.
struct Block: Codable, Identifiable, Equatable {
    enum Kind: String, Codable, CaseIterable {
        case heading = "Heading", words = "Text", bullets = "List", numbers = "Numbered list", checks = "Checklist"
        case lines = "Lines to write on", scale = "0 to 10 scale", table = "Table", blanks = "Name and date", diagram = "Diagram", divider = "Divider", space = "Space", card = "Card", picture = "Picture", drawing = "Drawing"
        var icon: String {
            switch self {
            case .heading: "textformat.size"
            case .words: "text.alignleft"
            case .bullets: "list.bullet"
            case .numbers: "list.number"
            case .checks: "checklist"
            case .lines: "pencil.line"
            case .scale: "slider.horizontal.below.rectangle"
            case .table: "tablecells"
            case .blanks: "signature"
            case .diagram: "circle.grid.cross"
            case .divider: "minus"
            case .space: "arrow.up.and.down"
            case .card: "rectangle.portrait.on.rectangle.portrait"
            case .picture: "photo"
            case .drawing: "pencil.and.scribble"
            }
        }
        /// Whether it has rows a person can add to.
        var hasRows: Bool { self == .lines || self == .table || self == .space }
        /// Whether there are words on it to style, and whether they can be moved to a side.
        var hasWords: Bool { !isPicture && self != .divider && self != .space }
        var aligns: Bool { [.heading, .words, .lines, .scale].contains(self) }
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
    /// What was written in its blanks: on the lines, after each label, in a table's boxes (five to a row), or the number
    /// chosen on a scale. What is left out prints blank, to write in by hand.
    var answers: [String]?
    /// Lines to write on, or empty rows in a table.
    var rows = 0
    var card: UUID?
    /// How much of the page's width a picture takes.
    var width = Width.large

    // How it looks, where that differs from the rest of the page. Nothing here means it goes with the page.
    var diagram: Diagram?
    var mark: Mark?
    var face: String?
    /// The size of its words, as a share of the page's.
    var size: Double?
    var bold: Bool?
    var italic: Bool?
    var align: Align?
    var color: Tint?
    var frame: Frame?

    enum Align: String, Codable, CaseIterable, Sendable {
        case left = "Left", center = "Center", right = "Right"
        var icon: String { switch self { case .left: "text.alignleft"; case .center: "text.aligncenter"; case .right: "text.alignright" } }
    }
    enum Frame: String, Codable, CaseIterable, Sendable { case bare = "Nothing", tint = "Tint", line = "Outline", tape = "Taped" }
    enum Mark: String, Codable, CaseIterable, Sendable { case line = "Line", dots = "Dots", tape = "Tape" }

    enum Width: Double, Codable, CaseIterable { case small = 0.34, medium = 0.6, large = 1 }

    /// A place for writing in, by its number.
    subscript(answer i: Int) -> String {
        get { answers.flatMap { i < $0.count ? $0[i] : nil } ?? "" }
        set {
            var all = answers ?? []
            while all.count <= i { all.append("") }
            all[i] = newValue
            answers = all.allSatisfy(\.isEmpty) ? nil : all
        }
    }
    static let across = 5

    /// The places still to be written in, in the order they are read.
    var blanks: [Int] {
        switch kind {
        case .lines: self[answer: 0].isEmpty ? [0] : []
        case .words: hint != nil && text.isEmpty ? [0] : []
        case .checks: items.indices.filter { items[$0].isEmpty }
        case .blanks: items.indices.filter { self[answer: $0].isEmpty }
        // the first box of a row is its name
        case .table: (0..<max(1, rows)).flatMap { r in items.indices.filter { $0 == 0 ? r >= names.count || names[r].isEmpty : self[answer: r * Self.across + $0].isEmpty }.map { r * Self.across + $0 } }
        default: []
        }
    }

    /// Everything that can be read on it.
    var said: [String] { [text] + items + names + (answers ?? []) }

    /// Without what was written in rows, columns and labels taken away since.
    var tidied: Block {
        guard let answers else { return self }
        var b = self
        for i in answers.indices where kind == .table ? i / Self.across >= max(1, rows) || i % Self.across >= items.count : kind == .blanks && i >= items.count { b[answer: i] = "" }
        return b
    }

    static func diagram(_ d: Diagram, _ items: [String] = []) -> Block {
        var b = Block(kind: .diagram, items: items, rows: d.start)
        b.diagram = d
        return b
    }

    static func blank(_ kind: Kind) -> Block {
        switch kind {
        case .bullets, .numbers, .checks: Block(kind: kind, items: [""])
        case .blanks: Block(kind: kind, items: ["Name", "Date"])
        case .space: Block(kind: kind, rows: 2)
        case .diagram: .diagram(.venn)
        case .lines: Block(kind: kind, rows: 3)
        case .scale: Block(kind: kind, items: ["Not at all", "Completely"])
        case .table: Block(kind: kind, items: ["", ""], rows: 3)
        case .heading, .words, .card, .picture, .drawing, .divider: Block(kind: kind)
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
