import Foundation

/// A guided meditation that leads, with a toy from Terra Forma that goes along with it, or a painting from Paint by
/// Moonlight. Each is one file in App/Meditations/, so a new one needs no code here: README, "Adding a meditation".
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
        /// Its name in Toys/src/lib.rs, and its picture's in the assets. Several meditations can share a toy. A painting's
        /// is its file's, in App/Meditations/ too.
        var id: String
        var name: String
        /// What to do with it, when it is played with freely.
        var hint: String
        /// What is there, for someone who can't see it.
        var shows: String
        /// White controls over it, and its own night.
        var dark: Bool
        /// Not a toy but a picture to paint by number (Moonlight/).
        var painting: Bool?
        var isPainting: Bool { painting == true }
        /// What the finger moves stays where it is held, and goes on by itself once let go. So the guide's finger stays down,
        /// goes on from wherever it or the person left off, and a `draw` names only the places to go to.
        var keeps: Bool?
        /// Drawn without its flicker, whatever the phone's Reduce Motion says.
        var steady: Bool?
    }

    /// Words shown, and the quiet after them.
    struct Line: Decodable, Hashable {
        var say: String
        /// Seconds of quiet once it is read.
        var rest: Double = 0
        /// Or how long the line lasts in all, where it keeps time with the toy.
        var lasts: Double?
        var hand: Hand?
        var paint: Paint?

        private enum Keys: CodingKey { case say, rest, lasts, hand, paint }
        init(from d: Decoder) throws {
            let c = try d.container(keyedBy: Keys.self)
            say = try c.decode(String.self, forKey: .say)
            rest = try c.decodeIfPresent(Double.self, forKey: .rest) ?? 0
            lasts = try c.decodeIfPresent(Double.self, forKey: .lasts)
            hand = try c.decodeIfPresent(Hand.self, forKey: .hand)
            paint = try c.decodeIfPresent(Paint.self, forKey: .paint)
        }

        /// About how long it takes to read.
        var reading: Double { 0.8 + Double(say.split(separator: " ").count) * 0.46 }
        /// About how long it is on the screen.
        var about: Double { max(reading + rest, lasts ?? 0) }
    }

    /// The number the guide takes up as the line begins. What is left of the one before fills then. With each breath out it
    /// fills a few shapes of its own, one after another, unless the person is painting.
    struct Paint: Decodable, Hashable {
        var number: Int
        /// Shapes a breath.
        var each: Int
        /// Seconds into the line before the first breath out, and from one to the next.
        var after: Double
        var every: Double
        /// Breaths out in the line.
        var breaths: Int

        /// When each shape starts to fill.
        var moments: [Double] { (0..<breaths).flatMap { b in (0..<each).map { after + Double(b) * every + Double($0) * 0.8 } } }

        /// What to do now, this far into the line: in for four seconds, and out while the shapes fill.
        func breath(at t: Double) -> String {
            if breaths == 1 { return "Tap it, or just watch" }
            return t >= after && (t - after).truncatingRemainder(dividingBy: every) < every - 4 ? "and slowly out" : "Breathe in"
        }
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
        /// Then let go, and leave the toy to itself.
        var go: Bool?
        /// Seconds into the line before any of it.
        var after: Double?

        struct Move: Equatable { var at: Double; var phase: UInt32; var point: CGPoint }

        /// Each touch: when, whether it is put down (0), moved (1) or lifted (2), and where. `from` is where the finger already
        /// is, with a toy that `keeps`: it sets off and arrives gently, and stays down.
        func moves(in size: CGSize, from: CGPoint? = nil) -> [Move] {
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
            } else if let draw, draw.count > (from == nil ? 1 : 0), draw.allSatisfy({ $0.count == 2 }) {
                let p = (from.map { [$0] } ?? []) + draw.map(place)
                // a toy that keeps up with the finger shows every step of a slow one
                let steps = from == nil ? 20 : max(20, Int((over ?? 3) * 30) / (p.count - 1))
                for i in 0..<(p.count - 1) {
                    // through each place, without corners
                    let a = p[max(0, i - 1)], b = p[i], c = p[i + 1], d = p[min(p.count - 1, i + 2)]
                    func mix(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat, _ u: CGFloat) -> CGFloat { 0.5 * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u * u + (3 * b - a - 3 * c + d) * u * u * u) }
                    for k in (i == 0 ? 0 : 1)...steps { let u = CGFloat(k) / CGFloat(steps); path.append(CGPoint(x: mix(a.x, b.x, c.x, d.x, u), y: mix(a.y, b.y, c.y, d.y, u))) }
                }
            }
            for (i, p) in path.enumerated() {
                let u = Double(i) / Double(path.count - 1)
                // the time at which a gentle start and stop (3s² - 2s³) has come this far
                let t = from == nil ? u : 0.5 - sin(asin(1 - 2 * u) / 3)
                out.append(Move(at: start + (over ?? 3) * t, phase: i == 0 ? 0 : 1, point: p))
            }
            if from == nil || go == true, let p = path.last { out.append(Move(at: start + (over ?? 3) + 0.02, phase: 2, point: p)) }
            if let hold, hold.count == 2 { out.append(Move(at: start, phase: 0, point: place(hold))) }
            return out
        }
    }

    /// Whole minutes, for the person choosing it.
    var minutes: Int { max(1, Int((lines.reduce(0) { $0 + $1.about } / 60).rounded())) }
}
