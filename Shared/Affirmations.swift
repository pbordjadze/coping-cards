import Foundation

/// Kind things to read, one at a time: in the app, and on a widget that turns to the next with each tap.
struct Affirmations: Codable, Equatable {
    struct Own: Codable, Identifiable, Equatable { var id = UUID(); var text: String }
    /// The person's own, which come first.
    var own: [Own] = []
    /// The ready-made ones put away, by number.
    var hidden: Set<Int> = []
    /// What they wear, by name; see `PageLook`.
    var look: String? = "Cut paper"

    /// Gentle and easy to believe: a grand one can sting on a hard day. The numbers are their places here, so new ones go last.
    static let ready = [
        "I can take this one moment at a time.", "My feelings make sense.", "This will pass. Feelings do.", "I am allowed to rest.",
        "I have gotten through hard days before.", "Small steps count.", "I can ask for help.", "I don't have to earn kindness.",
        "I can begin again at any time.", "It's okay to say no.", "I am doing the best I can today.", "I can feel afraid and still go on.",
        "My pace is a good pace.", "I am learning, and that takes time.", "I can set this down for now.", "I am more than my worst day.",
    ]
    var words: [String] { own.map(\.text) + Self.ready.indices.filter { !hidden.contains($0) }.map { Self.ready[$0] } }

    /// Where widgets remember the place, and the widget's own name.
    static let key = "affirmations"
    private static let file = Shelf.folder.deletingLastPathComponent().appending(path: "Affirmations.json")
    static func read() -> Affirmations {
        if let a = try? JSONDecoder().decode(Affirmations.self, from: Data(contentsOf: file)) { return a }
        // someone's own words: one that can't be read is kept beside the new one
        if FileManager.default.fileExists(atPath: file.path) { try? FileManager.default.copyItem(at: file, to: file.deletingLastPathComponent().appending(path: "Affirmations-old.json")) }
        return Affirmations()
    }
    func write() { try? JSONEncoder().encode(self).write(to: Self.file, options: .atomic) }

    /// Where the one that was showing is, after the list changed: still on it, or on the one that took its place.
    func place(after old: Affirmations, _ i: Int) -> Int {
        let was = old.words, now = words
        guard !was.isEmpty, !now.isEmpty else { return 0 }
        return now.firstIndex(of: was[i % was.count]) ?? min(i % was.count, now.count - 1)
    }

    /// The one showing now, or none when all are put away.
    func now() -> (words: String, place: Int)? {
        let w = words, i = Turn.at(Self.key, restarts: false)
        return w.isEmpty ? nil : (w[i % w.count], i % w.count)
    }
}
