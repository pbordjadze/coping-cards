import Foundation

// Reads every meditation as the app does and checks it: check.sh
@main enum Check {
    static func main() throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        var bad = 0
        func need(_ ok: Bool, _ what: String) { if !ok { print("  ✗ \(what)"); bad += 1 } }
        let toys = try String(contentsOf: root.appending(path: "Toys/src/lib.rs"), encoding: .utf8)
        if CommandLine.arguments.count > 2 { return try plan(root.appending(path: "App/Meditations/\(CommandLine.arguments[2]).json")) }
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
                let size = CGSize(width: 400, height: 860), all = l.hand?.moves(in: size, from: m.toy.keeps == true ? CGPoint(x: 200, y: 430) : nil) ?? []
                need(l.hand == nil || l.hand?.go == true || !all.isEmpty, "a hand that does nothing: \(l.say)")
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

    /// The guide's whole hand as a plan for the toy's own check (watch.sh): the app's `lead`, in `ToyScreen.swift`, without
    /// a person's touches.
    static func plan(_ file: URL) throws {
        let m = try JSONDecoder().decode(Meditation.self, from: Data(contentsOf: file)), keeps = m.toy.keeps == true
        let size = CGSize(width: 1179.0 / 3, height: 2556.0 / 3)
        var events: [[String: Any]] = [], starts: [Double] = [], t = 0.5, down: CGPoint?, last = CGPoint(x: size.width / 2, y: size.height / 2)
        func put(_ name: String, _ p: CGPoint, _ at: Double) { events.append(["t": at, name: [Double(p.x), Double(p.y)]]) }
        func lift(_ at: Double) { if let d = down { put("up", d, at) }; down = nil }
        for l in m.lines {
            starts.append(t)
            if let h = l.hand {
                if !keeps || h.go == true { lift(t) }
                for v in h.moves(in: size, from: keeps ? last : nil) {
                    if v.phase == 2 { lift(t + v.at) } else { put(down == nil ? "down" : "move", v.point, t + v.at); down = v.point }
                    last = v.point
                }
            }
            t += l.about
        }
        lift(t)
        let all: [String: Any] = ["size": [590, 1278], "ppp": 1.5, "seconds": t + 1, "fps": 30, "audio": true, "reduce_motion": m.toy.steady == true,
                                  "events": events, "shots": zip(starts, m.lines).map { $0 + $1.about * 0.8 }]
        print(String(decoding: try JSONSerialization.data(withJSONObject: all), as: UTF8.self))
    }
}
