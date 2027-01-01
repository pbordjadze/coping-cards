import Foundation

// Reads every meditation as the app does and checks it: check.sh
@main enum Check {
    static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        var bad = 0
        func need(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); bad += 1 } }
        let toys = try String(contentsOf: root.appending(path: "Toys/src/lib.rs"), encoding: .utf8)
        for f in try FileManager.default.contentsOfDirectory(at: root.appending(path: "App/Meditations"), includingPropertiesForKeys: nil).sorted(by: { $0.path < $1.path }) where f.pathExtension == "json" {
            let m = try JSONDecoder().decode(Meditation.self, from: Data(contentsOf: f))
            print("\(m.id): \(m.title), \(m.lines.count) lines, about \(m.minutes) minutes")
            need(f.deletingPathExtension().lastPathComponent == m.id, "the file is named for its id")
            if m.toy.isPainting {
                need(FileManager.default.fileExists(atPath: root.appending(path: "App/Meditations/\(m.toy.id).pbnt").path), "no painting \(m.toy.id).pbnt")
            } else {
                need(toys.contains("\"\(m.toy.id)\" =>"), "Toys/src/lib.rs has no toy \"\(m.toy.id)\"")
            }
            need(FileManager.default.fileExists(atPath: root.appending(path: "App/Assets.xcassets/\(m.toy.id).imageset").path), "no picture in the assets")
            need(m.note.count <= 22, "the note is too long for a tile")
            for l in m.lines {
                need(l.say.count <= 110, "too long to read at once: \(l.say)")
                let size = CGSize(width: 400, height: 860), all = l.hand?.moves(in: size) ?? []
                need(l.hand == nil || !all.isEmpty, "a hand that does nothing: \(l.say)")
                need(all.allSatisfy { CGRect(origin: .zero, size: size).contains($0.point) }, "a hand off the screen: \(l.say)")
                need((all.last?.at ?? 0) <= l.about + 0.1, "the hand is still going when the line ends: \(l.say)")
                need(l.paint == nil || m.toy.isPainting, "paint for a toy: \(l.say)")
                // a shape takes up to four seconds to fill
                need((l.paint?.moments.max() ?? 0) <= l.about - 3, "shapes still filling when the line ends: \(l.say)")
                need((l.paint.map { Double($0.each) * 0.8 <= $0.every } ?? true), "more shapes than a breath holds: \(l.say)")
            }
        }
        exit(bad == 0 ? 0 : 1)
    }
}
