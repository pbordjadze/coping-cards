import CardKit
import Foundation

// Apple's old Mac headers have a Point and a Style too; ours are meant everywhere
typealias Point = CardKit.Point
typealias Style = CardKit.Style

/// How one side was scanned. The photo is kept, so any of it can be changed later.
struct Scanned: Codable, Equatable {
    var quad: [Point]
    var size: CardSize
    var upright: Bool
    var turn = 0
    var look = Look.photo
    var paper = Paper.white
    var bright = 0.0
    var colour = 0.0
    var unruled = false
    /// A blank sheet already took the light and shadows out.
    var evened = false
}

struct SavedCard: Codable, Identifiable, Equatable {
    struct Online: Codable, Equatable { var id: String; var url: URL }

    var id = UUID()
    var name = ""
    var made = Date.now
    var changed = Date.now
    var front: Scanned
    var back: Scanned?
    var style = Style()
    /// Pieces the person left out of the decorations, by their place in what was lifted.
    var leaving: Set<Int> = []
    /// What the card's page online answers to; made here, before the first upload.
    var key: String?
    var online: Online?
    /// What is written on it, for search. Nil until it has been read.
    var words: String?
    /// Typed in the app, as the handout with the same id, rather than scanned.
    var typed: Bool?
    /// More on it than reads well at a card's size.
    var long: Bool?

    var title: String { name.isEmpty ? "Untitled card" : name }
}

/// Which side of a card.
enum Side: String { case front, back }

/// The cards on disk, in the folder the app and its widgets share. One folder a card:
/// card.json, the photos, the cleaned sides, and the widgets' pictures, drawn ahead by the app.
enum Shelf {
    static let group = "group.com.pbordjadze.copingcards"

    static let folder: URL = {
        let shared = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
        let root = (shared ?? URL.applicationSupportDirectory).appending(path: "Cards", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }()

    static func folder(_ id: UUID) -> URL { folder.appending(path: id.uuidString, directoryHint: .isDirectory) }
    static func photo(_ id: UUID, _ side: Side) -> URL { folder(id).appending(path: "\(side.rawValue)-photo.jpg") }
    static func clean(_ id: UUID, _ side: Side) -> URL { folder(id).appending(path: "\(side.rawValue).jpg") }
    static func widget(_ id: UUID, _ face: WidgetFace, _ shape: WidgetShape) -> URL { folder(id).appending(path: "widget-\(face.rawValue)-\(shape.rawValue).png") }
    static func trim(_ id: UUID) -> URL { folder(id).appending(path: "trim.png") }
    static func accent(_ id: UUID) -> URL { folder(id).appending(path: "accent.json") }
    static func lockWidget(_ id: UUID) -> URL { folder(id).appending(path: "widget-lock.png") }

    /// Newest first.
    static func cards() -> [SavedCard] {
        let ids = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return ids.compactMap { try? JSONDecoder().decode(SavedCard.self, from: Data(contentsOf: $0.appending(path: "card.json"))) }
            .sorted { $0.made > $1.made }
    }

    static func write(_ card: SavedCard) throws {
        try FileManager.default.createDirectory(at: folder(card.id), withIntermediateDirectories: true)
        try JSONEncoder().encode(card).write(to: folder(card.id).appending(path: "card.json"), options: .atomic)
    }

    static func delete(_ id: UUID) { try? FileManager.default.removeItem(at: folder(id)) }

    /// The card a widget shows when it shows a different one each day.
    static func today(_ cards: [SavedCard], _ date: Date = .now) -> SavedCard? {
        let day = Calendar.current.ordinality(of: .day, in: .era, for: date) ?? 0
        return cards.isEmpty ? nil : cards.sorted { $0.made < $1.made }[day % cards.count]
    }
}
