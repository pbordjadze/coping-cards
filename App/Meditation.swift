import Foundation

/// A guided meditation that leads, with a toy from Terra Forma that goes along with it. Each is one file in
/// App/Meditations/, so a new one needs no code here: README, "Adding a meditation".
struct Meditation: Decodable, Identifiable, Hashable {
    /// Its file's name.
    var id: String
    /// Where it comes in the list.
    var order: Int
    var title: String
    /// Under the title on its tile, short enough not to be cut off.
    var note: String
    /// What the toy is, in a line, before it starts.
    var about: String
    var toy: Toy
    var lines: [Line]

    struct Toy: Decodable, Hashable {
        /// Its name in Toys/src/lib.rs, and its picture's in the assets. Several meditations can share a toy.
        var id: String
        var name: String
        /// What to do with it, when it is played with freely.
        var hint: String
        /// What is there, for someone who can't see it.
        var shows: String
        /// White controls over it, and its own night.
        var dark: Bool
    }

    /// Something said, and the quiet after it.
    struct Line: Decodable, Hashable {
        var say: String
        /// Seconds of quiet once it is said.
        var rest: Double = 0
        /// Or how long the line lasts in all, where it keeps time with the toy.
        var lasts: Double?
        var hand: Hand?

        private enum Keys: CodingKey { case say, rest, lasts, hand }
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: Keys.self)
            say = try c.decode(String.self, forKey: .say)
            rest = try c.decodeIfPresent(Double.self, forKey: .rest) ?? 0
            lasts = try c.decodeIfPresent(Double.self, forKey: .lasts)
            hand = try c.decodeIfPresent(Hand.self, forKey: .hand)
        }

        /// About how long it takes to say, or to read.
        var reading: Double { 0.8 + Double(say.split(separator: " ").count) * 0.46 }
        /// About how long it is on the screen.
        var about: Double { max(reading + rest, lasts ?? 0) }
    }

    /// What the guide's own unseen finger does to the toy, as the line begins: the same few moves suit any toy.
    /// Places are parts of the screen's width and height.
    struct Hand: Decodable, Hashable {
        /// Tap here…
        var tap: [Double]?
        /// …this many times, this many seconds apart.
        var times: Int?
        var every: Double?
        /// Draw from place to place, smoothly…
        var draw: [[Double]]?
        /// …or round an arc: its middle, its radius in widths, where it starts and how far it goes, in turns.
        var round: [Double]?
        /// …taking this many seconds.
        var over: Double?
        /// Hold a finger here until the next line with a hand.
        var hold: [Double]?
        /// Seconds into the line before any of it.
        var after: Double?

        struct Move: Equatable { var at: Double; var phase: UInt32; var point: CGPoint }

        /// Each touch: when, whether it is put down (0), moved (1) or lifted (2), and where.
        func moves(in size: CGSize) -> [Move] {
            let start = after ?? 0
            func place(_ p: [Double]) -> CGPoint { CGPoint(x: p[0] * size.width, y: p[1] * size.height) }
            var out: [Move] = []
            if let tap, tap.count == 2 {
                for i in 0..<(times ?? 1) { let t = start + Double(i) * (every ?? 1); out += [Move(at: t, phase: 0, point: place(tap)), Move(at: t + 0.06, phase: 2, point: place(tap))] }
            }
            var path: [CGPoint] = []
            if let round, round.count == 5 {
                let m = place(round), r = round[2] * size.width
                path = (0...60).map { i in let a = (round[3] + round[4] * Double(i) / 60) * 2 * .pi; return CGPoint(x: m.x + cos(a) * r, y: m.y + sin(a) * r) }
            } else if let draw, draw.count > 1, draw.allSatisfy({ $0.count == 2 }) {
                let p = draw.map(place)
                for i in 0..<(p.count - 1) {
                    // through each place, without corners
                    let a = p[max(0, i - 1)], b = p[i], c = p[i + 1], d = p[min(p.count - 1, i + 2)]
                    func mix(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat, _ u: CGFloat) -> CGFloat { 0.5 * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u * u + (3 * b - a - 3 * c + d) * u * u * u) }
                    for k in (i == 0 ? 0 : 1)...20 { let u = CGFloat(k) / 20; path.append(CGPoint(x: mix(a.x, b.x, c.x, d.x, u), y: mix(a.y, b.y, c.y, d.y, u))) }
                }
            }
            for (i, p) in path.enumerated() { out.append(Move(at: start + (over ?? 3) * Double(i) / Double(path.count - 1), phase: i == 0 ? 0 : 1, point: p)) }
            if let p = path.last { out.append(Move(at: start + (over ?? 3) + 0.02, phase: 2, point: p)) }
            if let hold, hold.count == 2 { out.append(Move(at: start, phase: 0, point: place(hold))) }
            return out
        }
    }

    /// Whole minutes, for the person choosing it.
    var minutes: Int { max(1, Int((lines.reduce(0) { $0 + $1.about } / 60).rounded())) }
}
