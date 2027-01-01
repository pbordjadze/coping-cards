import Foundation

/// A pack as widgets know it: its name and cards. The app writes these down where its widgets can read them; packs only,
/// never clients, whose names stay in the app's own folder.
struct CardSet: Codable, Identifiable, Equatable {
    /// The favorites, as a set.
    static let favorites = UUID(uuidString: "7E3A115C-204B-4D90-8F61-0000000000FA")!

    var id: UUID
    var name: String
    var cards: [UUID]

    private static let file = Shelf.folder.deletingLastPathComponent().appending(path: "Sets.json")
    static func all() -> [CardSet] { (try? JSONDecoder().decode([CardSet].self, from: Data(contentsOf: file))) ?? [] }
    static func write(_ sets: [CardSet]) { try? JSONEncoder().encode(sets).write(to: file, options: .atomic) }
}

/// Which card or step a widget has been tapped to.
enum Turn {
    /// An exercise left this long starts over.
    static let rest: TimeInterval = 600
    private static var store: UserDefaults { UserDefaults(suiteName: Shelf.group) ?? .standard }

    static func last(_ key: String) -> Date { Date(timeIntervalSinceReferenceDate: store.double(forKey: "turned-\(key)")) }

    static func at(_ key: String, restarts: Bool, _ date: Date = .now) -> Int {
        restarts && date.timeIntervalSince(last(key)) >= rest ? 0 : max(0, store.integer(forKey: "turn-\(key)"))
    }

    static func start(_ key: String, at place: Int = 0) { store.set(place, forKey: "turn-\(key)") }

    static func next(_ key: String, of count: Int, restarts: Bool, _ date: Date = .now) {
        store.set((at(key, restarts: restarts, date) + 1) % max(1, count), forKey: "turn-\(key)")
        store.set(date.timeIntervalSinceReferenceDate, forKey: "turned-\(key)")
    }
}
