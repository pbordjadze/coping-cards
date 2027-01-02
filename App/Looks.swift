import CardKit
import Foundation

/// A whole look for a page: its paper, its colours, its lettering, and the art across its top. Each one is a way of making
/// pictures by hand, drawn here from nothing, so it is sharp at any size and belongs to the app.
enum PageLook: String, CaseIterable, Identifiable, Sendable {
    case cut = "Cut paper", ink = "Brush and ink", glow = "Glowing bay", poster = "Mid-century", pencil = "Colored pencil", engraved = "Engraved", minarets = "Minarets"

    var id: String { rawValue }
    /// Part of its templates' ids: never changes.
    var number: UInt8 { switch self { case .cut: 1; case .ink: 2; case .glow: 3; case .poster: 4; case .pencil: 5; case .engraved: 6; case .minarets: 7 } }

    var ground: Tint {
        switch self {
        case .cut: Tint(0.992, 0.910, 0.816)
        case .ink: Tint(0.949, 0.953, 0.937)
        case .glow: Tint(0.035, 0.066, 0.165)
        case .poster: Tint(0.976, 0.847, 0.525)
        case .pencil: Tint(1, 1, 0.996)
        case .engraved: Tint(0.925, 0.871, 0.757)
        case .minarets: Tint(0.925, 0.918, 0.898)
        }
    }
    var words: Tint {
        switch self {
        case .cut: Tint(0.20, 0.13, 0.12)
        case .ink: Tint(0.13, 0.13, 0.12)
        case .glow: Tint(0.91, 0.95, 1)
        case .poster: Tint(0.10, 0.16, 0.25)
        case .pencil: Tint(0.22, 0.22, 0.28)
        case .engraved: Tint(0.17, 0.12, 0.07)
        case .minarets: Tint(0.15, 0.15, 0.16)
        }
    }
    /// Its titles, rules and diagrams.
    var accent: Tint {
        switch self {
        case .cut: Tint(0.70, 0.22, 0.14)
        case .ink: Tint(0.62, 0.15, 0.12)
        case .glow: Tint(0.44, 0.88, 0.94)
        case .poster: Tint(0.05, 0.42, 0.43)
        case .pencil: Tint(0.38, 0.28, 0.66)
        case .engraved: Tint(0.42, 0.23, 0.09)
        case .minarets: Tint(0.27, 0.27, 0.29)
        }
    }
    var dark: Bool { ground.light < 0.5 }
    /// A dark page is printed on white paper, to save ink: its words go dark and its colour deepens.
    var printed: Tint { self == .glow ? Tint(0.05, 0.40, 0.50) : accent }

    var titleFace: String { switch self { case .cut: "Gill Sans"; case .ink: "Hoefler Text"; case .glow: "Avenir Next"; case .poster: "Futura"; case .pencil: "Bradley Hand"; case .engraved: "Didot"; case .minarets: "Noteworthy" } }
    var face: String { switch self { case .cut: "Gill Sans"; case .ink: "Hoefler Text"; case .glow: "Avenir Next"; case .poster: "Avenir"; case .pencil: "Chalkboard SE"; case .engraved: "Baskerville"; case .minarets: "Optima" } }
    var centered: Bool { self == .ink || self == .engraved || self == .minarets }
}

/// One thing painted: a shape filled in, or a line of one thickness. Sizes are in widths of the page.
struct Stroke {
    var points: [CGPoint]
    var tint: Tint
    var alpha = 1.0
    /// A line this thick, or nothing for a shape.
    var line: CGFloat?
}

extension PageLook {
    /// The art across the top, 1 wide and `high` tall, back to front. The same every time.
    /// `paper` is what is under it, when that isn't the look's own.
    func art(_ high: CGFloat, on paper: Tint? = nil) -> [Stroke] {
        var p = Painter(high, paper ?? ground)
        switch self {
        case .cut: cutPaper(&p)
        case .ink: brush(&p)
        case .glow: bay(&p)
        case .poster: tiles(&p)
        case .pencil: meadow(&p)
        case .engraved: moon(&p)
        case .minarets: towers(&p)
        }
        return p.out
    }

    /// What the looks share: a moon's gold, moonlight on dark water, plum and midnight. The app's own colours are `Theme`'s.
    static let gold = Tint(0.788, 0.635, 0.290), pale = Tint(0.965, 0.875, 0.620), plum = Tint(0.482, 0.247, 0.494), midnight = Tint(0.184, 0.247, 0.439)

    /// The height it is drawn at when about this much is wanted: the tiles come in whole rows.
    func height(_ about: CGFloat) -> CGFloat { self == .poster ? max(1, (about * 8 - 0.3).rounded()) / 8 + 0.014 : about }

    /// The little shape before each thing in a list, within 1 by 1.
    var bullet: [CGPoint] {
        func around(_ n: Int, _ r: (Int) -> CGFloat, _ turn: CGFloat = -.pi / 2) -> [CGPoint] {
            (0..<n).map { i in let a = turn + CGFloat(i) * 2 * .pi / CGFloat(n); return CGPoint(x: 0.5 + cos(a) * r(i), y: 0.5 + sin(a) * r(i)) }
        }
        switch self {
        case .cut: return Painter.leaf(CGPoint(x: 0.05, y: 0.75), CGPoint(x: 0.95, y: 0.25), 0.24)
        case .ink, .glow: return around(24) { _ in 0.28 }
        // the spots of its tiles
        case .minarets: return around(8) { _ in 0.34 }
        case .poster: return around(4) { _ in 0.4 }
        case .pencil: return around(10) { $0 % 2 == 0 ? 0.48 : 0.21 }
        case .engraved: return around(8) { $0 % 2 == 0 ? 0.48 : 0.15 }
        }
    }

    // MARK: Cut paper: sheets laid over one another, each casting a shadow

    private func cutPaper(_ p: inout Painter) {
        let h = p.high
        p.box(0, 0, 1, h, Tint(0.976, 0.847, 0.667))
        p.sheet(Painter.circle(0.73, h * 0.40, h * 0.27), Self.plum)
        p.sheet(Painter.crescent(0.73, h * 0.40, h * 0.17), Self.gold)
        for (x, y, s) in [(CGFloat(0.55), CGFloat(0.17), CGFloat(0.022)), (0.905, 0.15, 0.016)] { p.sheet(Painter.star(x, y * h, s), Self.gold) }
        let hills: [(CGFloat, CGFloat, CGFloat, CGFloat, Tint)] = [
            (0.50, 0.13, 1.1, 0.3, Tint(0.918, 0.635, 0.443)), (0.60, 0.15, 1.5, 2.1, Tint(0.808, 0.373, 0.255)),
            (0.72, 0.12, 1.2, 4.0, Tint(0.345, 0.180, 0.365)), (0.82, 0.10, 1.7, 5.2, Tint(0.122, 0.361, 0.365)),
        ]
        for (i, k) in hills.enumerated() {
            p.sheet(p.hill(k.0 * h, k.1 * h, k.2, k.3), k.4)
            if i == 2 {
                // fronds stand between the last two hills
                for (x, t, s) in [(CGFloat(0.10), CGFloat(-0.25), CGFloat(0.62)), (0.20, 0.12, 0.46), (0.91, 0.18, 0.58)] { frond(&p, CGPoint(x: x, y: h * 0.98), t, h * s, Tint(0.867, 0.667, 0.282)) }
            }
        }
        for (x, y, s) in [(CGFloat(0.30), CGFloat(0.22), CGFloat(0.030)), (0.37, 0.15, 0.022), (0.43, 0.27, 0.018)] {
            for side: CGFloat in [-1, 1] { p.sheet(Painter.leaf(CGPoint(x: x, y: y * h), CGPoint(x: x + side * s, y: y * h - s * 0.55), 0.16), Tint(0.345, 0.180, 0.365)) }
        }
        p.sheet(p.hill(h * 0.93, h * 0.05, 1.3, 1.0), p.ground)
    }

    func frond(_ p: inout Painter, _ foot: CGPoint, _ lean: CGFloat, _ tall: CGFloat, _ tint: Tint) {
        func stem(_ t: CGFloat) -> CGPoint { CGPoint(x: foot.x + lean * tall * t * t, y: foot.y - tall * t) }
        for i in 2..<8 {
            let t = CGFloat(i) / 8, at = stem(t), long = tall * 0.36 * (1.15 - t)
            for side: CGFloat in [-1, 1] { p.sheet(Painter.leaf(at, CGPoint(x: at.x + side * long * 0.85 + lean * long * 0.5, y: at.y - long * 0.75), 0.2), tint) }
        }
        p.sheet(Painter.leaf(stem(0.86), stem(1.12), 0.24), tint)
        p.line((0...10).map { stem(CGFloat($0) / 10) }, tint, h: 0.006)
    }

    // MARK: Brush and ink: washes that fade down into mist

    private func brush(_ p: inout Painter) {
        let h = p.high, grey = Tint(0.20, 0.22, 0.24)
        // the moon, in one wash of gold, and its outline gone over in ink
        let crescent = Painter.crescent(0.24, h * 0.19, h * 0.135)
        for k in 0..<3 { p.shape(Painter.crescent(0.24 + 0.002 * CGFloat(k), h * 0.19 + 0.002 * CGFloat(k), h * (0.135 - 0.004 * CGFloat(k))), Self.gold, 0.42) }
        p.line(crescent + [crescent[0]], Tint(0.10, 0.10, 0.10), h: 0.0026, 0.75)
        for (x, y, s) in [(CGFloat(0.345), CGFloat(0.13), CGFloat(0.016)), (0.115, 0.17, 0.011)] { p.shape(Painter.star(x, y * h, s), Tint(0.10, 0.10, 0.10), 0.8) }
        let ranges: [(CGFloat, CGFloat, Double, UInt64)] = [(0.44, 0.20, 0.045, 3), (0.53, 0.34, 0.065, 8), (0.68, 0.24, 0.085, 21)]
        for (base, tall, dark, seed) in ranges {
            var r = Dice(seed)
            let peaks = (0..<5).map { i in (x: (CGFloat(i) + 0.1 + r.next() * 0.8) / 4.6, tall: tall * (0.35 + 0.65 * r.next()), wide: 0.09 + 0.09 * r.next()) }
            let jag = (0..<121).map { _ in r.next() - 0.5 }
            let ridge = (0...120).map { i -> CGPoint in
                let x = CGFloat(i) / 120, up = peaks.map { $0.tall / (1 + pow(abs(x - $0.x) / $0.wide, 1.7)) }.max()!
                return CGPoint(x: x, y: (base - up) * h + jag[i] * 0.006)
            }
            // laid on in many thin washes, each reaching a little further down
            for k in 1...11 { p.shape(ridge + ridge.reversed().map { CGPoint(x: $0.x, y: $0.y + h * 0.030 * CGFloat(k)) }, grey, dark) }
            p.line(ridge, grey, h: 0.0022, dark * 5)
        }
        // one branch, one stroke, and its leaves
        var r = Dice(5)
        let branch = (0...24).map { i -> CGPoint in let t = CGFloat(i) / 24; return CGPoint(x: 1.02 - 0.42 * t, y: h * (0.10 + 0.22 * t - 0.10 * sin(t * 5))) }
        p.shape(Painter.ribbon(branch) { 0.0075 * (1.15 - $0) }, Tint(0.10, 0.10, 0.10), 0.9)
        for i in stride(from: 3, to: 25, by: 2) {
            for _ in 0..<2 {
                let a = 0.5 + r.next() * 1.7, long = 0.035 + 0.03 * r.next(), from = branch[i]
                p.shape(Painter.leaf(from, CGPoint(x: from.x - cos(a) * long, y: from.y + sin(a) * long), 0.13), Tint(0.10, 0.10, 0.10), 0.45 + 0.45 * Double(r.next()))
            }
        }
        for (x, y, s) in [(CGFloat(0.42), CGFloat(0.30), CGFloat(0.016)), (0.465, 0.24, 0.012), (0.50, 0.33, 0.010)] {
            p.line([CGPoint(x: x - s, y: y * h - s * 0.4), CGPoint(x: x - s * 0.4, y: y * h - s * 0.5), CGPoint(x: x, y: y * h), CGPoint(x: x + s * 0.4, y: y * h - s * 0.5), CGPoint(x: x + s, y: y * h - s * 0.4)], Tint(0.10, 0.10, 0.10), h: 0.0028, 0.8)
        }
        // the seal
        let s: CGFloat = 0.040, x: CGFloat = 0.90, y = h * 0.70
        p.shape([CGPoint(x: x, y: y), CGPoint(x: x + s, y: y + 0.001), CGPoint(x: x + s - 0.001, y: y + s), CGPoint(x: x + 0.001, y: y + s - 0.001)], Tint(0.70, 0.16, 0.12), 0.92)
        p.shape(Painter.leaf(CGPoint(x: x + s * 0.18, y: y + s * 0.84), CGPoint(x: x + s * 0.84, y: y + s * 0.18), 0.26), p.ground)
        p.line([CGPoint(x: x + s * 0.24, y: y + s * 0.78), CGPoint(x: x + s * 0.66, y: y + s * 0.36)], Tint(0.70, 0.16, 0.12), h: 0.003)
    }

    // MARK: Glowing bay: light stirred into dark water

    private func bay(_ p: inout Painter) {
        let h = p.high, blue = Tint(0.30, 0.62, 1), pale = Tint(0.75, 0.97, 1)
        var r = Dice(11)
        p.box(0, 0, 1, h, Tint(0.045, 0.085, 0.215))
        for k in 1...8 { p.box(0, h * (1 - 0.06 * CGFloat(k)), 1, h * 0.06 * CGFloat(k), ground, 0.2) }
        for _ in 0..<46 { p.dot(r.next(), r.next() * h * 0.42, 0.0009 + 0.0014 * r.next(), pale, 0.25 + 0.5 * Double(r.next())) }
        // no star shows through its dark side, and its light fades out by small steps
        p.shape(Painter.circle(0.79, h * 0.25, h * 0.11), Tint(0.045, 0.085, 0.215))
        for k in 0..<12 { p.dot(0.79, h * 0.25, h * 0.11 * (1.1 + 0.11 * CGFloat(k)), Self.pale, 0.013) }
        p.shape(Painter.crescent(0.79, h * 0.25, h * 0.11), Self.pale)
        for (x, y, s) in [(CGFloat(0.66), CGFloat(0.13), CGFloat(0.015)), (0.56, 0.24, 0.009), (0.91, 0.13, 0.010)] { p.dot(x, y * h, s * 0.8, Self.pale, 0.10); p.shape(Painter.star(x, y * h, s), Self.pale, 0.95) }
        // a finger drawn round through the water
        func swirl(_ t: CGFloat) -> CGPoint {
            let a = t * 2.35 * 2 * .pi + 2.5, q = 0.03 + 0.30 * t
            return CGPoint(x: 0.36 + cos(a) * q * 1.1, y: h * 0.62 + sin(a) * q * h * 1.15)
        }
        for i in 0..<620 {
            let t = pow(CGFloat(i) / 620, 0.62), at = swirl(t), loose = (r.next() + r.next() - 1) * (0.016 + 0.026 * t), side = r.next() * 2 * .pi, near = 1 - min(1, abs(loose) * 32)
            p.dot(at.x + cos(side) * loose, at.y + sin(side) * loose * 0.8, 0.0010 + 0.0024 * r.next() * near, near > 0.55 ? pale : blue, 0.35 + 0.6 * Double(near))
        }
        for i in 0..<34 { let at = swirl(pow(CGFloat(i) / 34, 0.62)); p.dot(at.x, at.y, 0.022, blue, 0.055) }
        // fish, by the light they leave
        for (x, y, l, d) in [(CGFloat(0.66), CGFloat(0.66), CGFloat(0.17), CGFloat(0.05)), (0.74, 0.80, 0.13, -0.03), (0.60, 0.88, 0.09, 0.03)] {
            let way = (0...20).map { i -> CGPoint in let t = CGFloat(i) / 20; return CGPoint(x: x + l * t, y: h * y + d * sin(t * 3)) }
            p.shape(Painter.ribbon(way) { 0.010 * $0 }, blue, 0.16)
            p.shape(Painter.ribbon(way) { 0.0042 * $0 }, pale, 0.85)
            p.glow(way[20].x, way[20].y, 0.0045, pale, 0.6)
        }
        for (x, y, n) in [(CGFloat(0.90), CGFloat(0.72), 3), (0.10, 0.86, 2)] {
            for k in 1...n { let q = CGFloat(k) * 0.022; p.line(Painter.oval(x, y * h, q, q * 0.34), pale, h: 0.0016, 0.6 / Double(k)) }
        }
    }

    // MARK: Mid-century: flat shapes on a grid

    private func tiles(_ p: inout Painter) {
        let h = p.high, across = 8, s = 1 / CGFloat(across), down = max(1, Int((h / s).rounded(.down)))
        let red = Tint(0.843, 0.286, 0.196), gold = Tint(0.925, 0.663, 0.180), teal = Tint(0.082, 0.463, 0.467), navy = Self.midnight, sky = Tint(0.580, 0.780, 0.765), cream = Tint(0.980, 0.925, 0.816)
        let pairs: [(Tint, Tint, Tint)] = [(red, cream, gold), (gold, navy, red), (teal, sky, cream), (navy, gold, sky), (cream, red, teal), (sky, navy, cream)]
        var r = Dice(29), last = -1, kinds: [Int] = []
        for row in 0..<down {
            for col in 0..<across {
                let x = CGFloat(col) * s, y = CGFloat(row) * s
                var pick = Int(r.next() * 6), kind = Int(r.next() * 7)
                if pick == last { pick = (pick + 1) % 6 }
                while kind == kinds.last || (row > 0 && kind == kinds[kinds.count - across]) { kind = (kind + 1) % 7 }
                // the moon is always out, whatever the dice say
                if row == 0, col == 5 { kind = 2 }
                last = pick
                kinds.append(kind)
                let (back, a, b) = pairs[pick], turn = Int(r.next() * 4)
                p.box(x, y, s + 0.001, s + 0.001, back)
                func at(_ u: CGFloat, _ v: CGFloat) -> CGPoint {
                    let (q, w) = [(u, v), (1 - v, u), (1 - u, 1 - v), (v, 1 - u)][turn]
                    return CGPoint(x: x + q * s, y: y + w * s)
                }
                func wedge(_ q: CGFloat) -> [CGPoint] { [at(0, 0)] + (0...16).map { let t = CGFloat($0) / 16 * .pi / 2; return at(cos(t) * q, sin(t) * q) } }
                switch kind {
                case 0: p.shape(wedge(1), a); p.shape(wedge(0.62), b); p.shape(wedge(0.28), a)
                case 1:  // a leaf
                    p.shape((0...16).map { let t = CGFloat($0) / 16 * .pi / 2; return at(1 - cos(t), sin(t)) } + (0...16).map { let t = CGFloat($0) / 16 * .pi / 2; return at(cos(t), 1 - sin(t)) }, a)
                    p.line([at(0.08, 0.08), at(0.92, 0.92)], back, h: 0.004)
                case 2:  // the moon by night, whatever the others are
                    p.box(x, y, s + 0.001, s + 0.001, navy)
                    p.shape(Painter.crescent(x + s * 0.48, y + s * 0.52, s * 0.35), gold)
                case 3:  // a star, and thin rays with balls on their ends
                    for k in 0..<4 {
                        let t = (CGFloat(k) + 0.5) * .pi / 2, q = s * 0.27, c = CGPoint(x: x + s / 2, y: y + s / 2), e = CGPoint(x: c.x + cos(t) * q, y: c.y + sin(t) * q)
                        p.line([c, e], a, h: 0.0036)
                        p.dot(e.x, e.y, s * 0.045, b, 1)
                    }
                    p.shape(Painter.star(x + s / 2, y + s / 2, s * 0.44), a)
                case 4: for k in 0..<3 { let v = CGFloat(k) / 3; p.shape([at(0, v), at(1, v + 1 / 6), at(0, v + 1 / 3)], k == 1 ? b : a) }
                case 5:  // a bird
                    p.shape((0...16).map { let t = CGFloat($0) / 16 * .pi; return CGPoint(x: x + s * (0.5 - 0.36 * cos(t)), y: y + s * (0.42 + 0.36 * sin(t))) }, a)
                    p.shape([CGPoint(x: x + s * 0.66, y: y + s * 0.42), CGPoint(x: x + s * 0.76, y: y + s * 0.18), CGPoint(x: x + s * 0.95, y: y + s * 0.30), CGPoint(x: x + s * 0.86, y: y + s * 0.42)], a)
                    p.shape([CGPoint(x: x + s * 0.28, y: y + s * 0.42), CGPoint(x: x + s * 0.60, y: y + s * 0.42), CGPoint(x: x + s * 0.44, y: y + s * 0.66)], b)
                    p.dot(x + s * 0.78, y + s * 0.29, s * 0.025, back, 1)
                default: p.shape(Painter.circle(x + s / 2, y + s / 2, s * 0.5), a); p.shape([at(0.5, 0)] + (0...16).map { let t = CGFloat($0) / 16 * .pi - .pi / 2; return at(0.5 + cos(t) * 0.5, 0.5 + sin(t) * 0.5) }, b)
                }
            }
        }
        // what the grid leaves of the height is a band
        let foot = CGFloat(down) * s
        p.box(0, foot, 1, min(0.014, max(0, h - foot)), navy)
    }

    // MARK: Colored pencil: a meadow in hatching

    private func meadow(_ p: inout Painter) {
        let h = p.high
        var r = Dice(41)
        func hatch(_ n: Int, _ tint: Tint, _ alpha: Double, _ long: CGFloat, _ angle: CGFloat, _ wide: CGFloat = 0.0036, _ place: () -> CGPoint) {
            for _ in 0..<n {
                let c = place(), a = angle + (r.next() - 0.5) * 0.25, l = long * (0.6 + 0.7 * r.next()) / 2, bow = (r.next() - 0.5) * 0.006
                p.line([CGPoint(x: c.x - cos(a) * l, y: c.y - sin(a) * l), CGPoint(x: c.x + bow, y: c.y + bow), CGPoint(x: c.x + cos(a) * l, y: c.y + sin(a) * l)], tint, h: wide, alpha * (0.6 + 0.6 * Double(r.next())))
            }
        }
        var d = Dice(7)
        hatch(300, Tint(0.52, 0.56, 0.88), 0.42, 0.075, -0.85) { CGPoint(x: d.next(), y: pow(d.next(), 1.3) * h * 0.66) }
        // the moon, coloured in over its outline, and its stars
        let crescent = Painter.crescent(0.24, h * 0.29, h * 0.19), yellow = Tint(0.95, 0.68, 0.14)
        p.shape(crescent, p.ground, 0.9)
        p.shape(crescent, yellow, 0.45)
        for k in 0..<46 {
            // each stroke runs across from one side to the other, leaning as a hand does
            let y = h * (0.10 + 0.38 * CGFloat(k) / 45), inside = Painter.across(crescent, y + (d.next() - 0.5) * 0.003)
            for s in stride(from: 0, to: inside.count - 1, by: 2) { p.line([CGPoint(x: inside[s] + 0.002, y: y + 0.006), CGPoint(x: inside[s + 1] - 0.002, y: y - 0.006)], yellow, h: 0.0042, 0.75) }
        }
        p.line(crescent + [crescent[0]], Tint(0.88, 0.56, 0.10), h: 0.0036, 0.85)
        for (x, y, s) in [(CGFloat(0.38), CGFloat(0.14), CGFloat(0.024)), (0.60, 0.20, 0.018), (0.88, 0.13, 0.024)] {
            let star = Painter.star(x, y * h, s)
            p.shape(star, yellow, 0.9)
            p.line(star + [star[0]], Tint(0.88, 0.56, 0.10), h: 0.0028, 0.8)
        }
        func land(_ x: CGFloat, _ base: CGFloat, _ tall: CGFloat, _ f: CGFloat, _ o: CGFloat) -> CGFloat { h * (base + tall * sin(x * f + o)) }
        hatch(420, Tint(0.36, 0.60, 0.62), 0.55, 0.06, -0.5) { let x = d.next(); return CGPoint(x: x, y: land(x, 0.56, 0.07, 5, 0.6) + d.next() * h * 0.22) }
        hatch(560, Tint(0.45, 0.68, 0.26), 0.62, 0.05, -1.15) { let x = d.next(); return CGPoint(x: x, y: land(x, 0.72, 0.05, 6.5, 3) + d.next() * h * 0.17) }
        hatch(150, Tint(0.20, 0.45, 0.22), 0.7, 0.035, -1.5) { let x = d.next(); return CGPoint(x: x, y: land(x, 0.86, 0.03, 9, 1) + d.next() * h * 0.05) }
        let petals = [Tint(0.86, 0.22, 0.36), Tint(0.55, 0.34, 0.76), Tint(0.96, 0.52, 0.18), Tint(0.90, 0.40, 0.66)]
        for i in 0..<11 {
            let x = 0.05 + CGFloat(i) * 0.09 + (d.next() - 0.5) * 0.03, foot = h * (0.90 + 0.03 * d.next()), top = h * (0.50 + 0.20 * d.next()), lean = (d.next() - 0.5) * 0.03, q = 0.020 + 0.010 * d.next(), tint = petals[i % 4]
            let stem = (0...8).map { k -> CGPoint in let t = CGFloat(k) / 8; return CGPoint(x: x + lean * t * t, y: foot + (top - foot) * t) }
            p.line(stem, Tint(0.20, 0.45, 0.22), h: 0.0042, 0.95)
            p.line([stem[3], CGPoint(x: stem[3].x + 0.018, y: stem[3].y - 0.022)], Tint(0.20, 0.45, 0.22), h: 0.006, 0.8)
            p.shape(Painter.circle(x + lean, top, q * 1.02), p.ground, 0.9)
            for k in 0..<26 {
                let a = CGFloat(k) * 2 * .pi / 26 + (d.next() - 0.5) * 0.15, out = q * (k % 4 == 0 ? 0.82 : 1.12)
                p.line([CGPoint(x: x + lean + cos(a) * q * 0.25, y: top + sin(a) * q * 0.25), CGPoint(x: x + lean + cos(a) * out, y: top + sin(a) * out)], tint, h: 0.0042, 0.85)
            }
            p.line((0...20).map { k in let t = CGFloat(k) / 20, a = t * 6 * .pi; return CGPoint(x: x + lean + cos(a) * q * 0.34 * t, y: top + sin(a) * q * 0.34 * t) }, Tint(0.97, 0.76, 0.20), h: 0.004, 1)
        }
    }

    // MARK: Engraved: one set of lines, thick where it is dark

    private func moon(_ p: inout Painter) {
        let h = p.high, tint = words, cx: CGFloat = 0.5, cy = h * 0.42, q = h * 0.30, sea = h * 0.70, rows = Int(h / 0.0078)
        // where its dark seas lie, in moon radii, and how wide each is
        let seas: [(CGFloat, CGFloat, CGFloat)] = [(-0.35, -0.38, 0.36), (0.12, -0.34, 0.26), (0.38, -0.12, 0.28), (-0.52, 0.10, 0.34), (-0.15, 0.30, 0.22), (0.62, 0.02, 0.16)]
        func noise(_ x: CGFloat, _ y: CGFloat) -> CGFloat { (sin(x * 11 + y * 23) + sin(x * 23 - y * 31 + 2) * 0.6 + sin(x * 5 + 1.3) * 0.9 + sin(x * 41 + y * 9 + 4) * 0.3) / 2.8 }
        /// How dark it is there, from nothing to 1.
        func dark(_ x: CGFloat, _ y: CGFloat) -> CGFloat {
            let dx = x - cx, dy = y - cy, d = (dx * dx + dy * dy).squareRoot()
            if y > sea {
                let deep = (y - sea) / (h - sea), path = abs(dx) / (q * (0.55 + 1.1 * deep))
                let shimmer = 0.5 + 0.5 * sin(x * (95 - 45 * deep) + sin(y * 300) * 2.4)
                return path < 1 ? 0.10 + 0.62 * path * path * shimmer : 0.50 + 0.36 * shimmer
            }
            if d < q {
                // a full moon, darker to one side, with its seas
                let ball = (dx * 0.75 + dy * 0.65) / q, marks = seas.map { s in max(0, 1 - hypot(dx / q - s.0, dy / q - s.1) / s.2) }.max()!
                return max(0.04, 0.10 + max(0, ball) * 0.40 + min(0.34, marks * 0.9))
            }
            let cloud = noise(x * 0.9, y * 3.2), ring = max(0, 1 - (d - q) / (q * 0.9))
            return max(0.10, 0.80 - 0.16 * ring - max(0, cloud - 0.12) * 0.75)
        }
        p.shape(Painter.circle(cx, cy, q), Self.gold, 0.42)
        for i in 0..<rows {
            let y0 = (CGFloat(i) + 0.5) * 0.0078, fade = min(1, (h - y0) / (h * 0.10) + 0.05)
            let way = (0...220).map { k -> CGPoint in
                let x = CGFloat(k) / 220, dx = x - cx, wave = y0 > sea ? sin(x * 60 + CGFloat(i) * 1.9) * 0.0014 : 0
                // the lines bulge over the moon
                let inside = max(0, 1 - (dx * dx + (y0 - cy) * (y0 - cy)) / (q * q))
                return CGPoint(x: x, y: y0 + wave + (y0 - cy) / q * inside * 0.006)
            }
            p.shape(Painter.ribbon(way, at: { c in 0.0078 * 0.47 * min(1, dark(c.x, c.y)) * fade }), tint)
        }
        p.line(Painter.circle(cx, cy, q) + [CGPoint(x: cx + q, y: cy)], tint, h: 0.0022)
        for (x, y, s) in [(CGFloat(0.13), CGFloat(0.20), CGFloat(0.026)), (0.86, 0.15, 0.022), (0.79, 0.42, 0.016), (0.27, 0.40, 0.014)] {
            let star = Painter.star(x, y * h, s)
            p.shape(star, p.ground)
            p.line(star + [star[0]], tint, h: 0.0014)
        }
        // a ship, far out
        let x: CGFloat = 0.20, y = sea + 0.004, s = h * 0.15
        p.shape([CGPoint(x: x - s * 0.55, y: y - s * 0.16), CGPoint(x: x + s * 0.60, y: y - s * 0.20), CGPoint(x: x + s * 0.42, y: y + s * 0.05), CGPoint(x: x - s * 0.40, y: y + s * 0.05)], tint)
        for (o, t, w) in [(CGFloat(-0.25), CGFloat(0.85), CGFloat(0.20)), (0.05, 1.1, 0.25), (0.34, 0.8, 0.18)] {
            p.line([CGPoint(x: x + s * o, y: y - s * 0.1), CGPoint(x: x + s * o, y: y - s * t)], tint, h: 0.0022)
            for k in 0..<2 {
                let top = y - s * (t - 0.05 - 0.36 * CGFloat(k)), low = top + s * 0.30, a = s * w * (0.75 + 0.3 * CGFloat(k))
                let sail = [CGPoint(x: x + s * o - a, y: top), CGPoint(x: x + s * o + a, y: top), CGPoint(x: x + s * o + a * 1.25, y: low), CGPoint(x: x + s * o, y: low - s * 0.05), CGPoint(x: x + s * o - a * 0.9, y: low)]
                p.shape(sail, p.ground)
                p.line(sail + [sail[0]], tint, h: 0.0016)
            }
        }
    }
}

/// Numbers that look thrown but are the same every time.
struct Dice {
    private var s: UInt64
    init(_ seed: UInt64) { s = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }
    mutating func next() -> CGFloat {
        s ^= s << 13
        s ^= s >> 7
        s ^= s << 17
        return CGFloat(s >> 11) / CGFloat(UInt64(1) << 53)
    }
}

/// Keeps what is painted, back to front.
struct Painter {
    let high: CGFloat
    let ground: Tint
    private(set) var out: [Stroke] = []
    init(_ high: CGFloat, _ ground: Tint) { self.high = high; self.ground = ground }

    mutating func shape(_ points: [CGPoint], _ tint: Tint, _ alpha: Double = 1) { out.append(Stroke(points: points, tint: tint, alpha: alpha)) }
    mutating func line(_ points: [CGPoint], _ tint: Tint, h: CGFloat, _ alpha: Double = 1) { out.append(Stroke(points: points, tint: tint, alpha: min(1, alpha), line: h)) }
    mutating func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ tint: Tint, _ alpha: Double = 1) {
        shape([CGPoint(x: x, y: y), CGPoint(x: x + w, y: y), CGPoint(x: x + w, y: y + h), CGPoint(x: x, y: y + h)], tint, alpha)
    }
    mutating func dot(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ tint: Tint, _ alpha: Double) { shape(Self.oval(x, y, r, r, r > 0.01 ? 40 : 10), tint, alpha) }
    mutating func glow(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ tint: Tint, _ alpha: Double) {
        for k: CGFloat in [3.4, 2.7, 2.1, 1.6, 1.25] { dot(x, y, r * k, tint, alpha * 0.07) }
        dot(x, y, r, tint, alpha)
    }
    /// A sheet of paper laid on top, with its shadow and the pale edge scissors leave.
    mutating func sheet(_ points: [CGPoint], _ tint: Tint) {
        for (d, a) in [(CGFloat(0.007), 0.06), (0.0045, 0.08), (0.0022, 0.10)] { shape(points.map { CGPoint(x: $0.x + d * 0.5, y: $0.y - d) }, Tint(0.18, 0.06, 0.05), a) }
        shape(points, tint)
        line(points + [points[0]], Tint(1, 0.98, 0.93), h: 0.0012, 0.35)
    }

    func hill(_ y: CGFloat, _ tall: CGFloat, _ f: CGFloat, _ o: CGFloat) -> [CGPoint] {
        (0...80).map { i in let x = CGFloat(i) / 80 * 1.04 - 0.02; return CGPoint(x: x, y: y - tall * (sin(x * f * 2 * .pi + o) * 0.7 + sin(x * f * 4.3 * .pi + o * 2) * 0.3)) } + [CGPoint(x: 1.02, y: high * 1.1), CGPoint(x: -0.02, y: high * 1.1)]
    }

    /// Paint by Moonlight's crescent, `r` from its middle to its edge. Every look has one, and a star or two, in its own hand.
    static func crescent(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> [CGPoint] {
        func arc(_ cx: CGFloat, _ cy: CGFloat, _ q: CGFloat, _ from: CGFloat, _ to: CGFloat) -> [CGPoint] {
            (0...28).map { (k: Int) -> CGPoint in let a: CGFloat = (from + (to - from) * CGFloat(k) / 28) * .pi / 180; return CGPoint(x: x + (cx + cos(a) * q) * r, y: y + (cy + sin(a) * q) * r) }
        }
        return arc(0, 0, 1, -81.75, -326.7) + arc(0.2465, -0.1112, 0.8846, 48.24, 263.31)
    }
    /// Its star, with four long arms.
    static func star(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> [CGPoint] {
        (0..<4).flatMap { (k: Int) -> [CGPoint] in
            let a = CGFloat(k) * .pi / 2
            return (0..<6).map { (j: Int) -> CGPoint in
                // from the tip of one arm round to the next, by way of almost the middle
                let t = CGFloat(j) / 6, u = (1 - t) * (1 - t) + 0.24 * t * (1 - t), v = t * t + 0.24 * t * (1 - t)
                return CGPoint(x: x + (cos(a) * u - sin(a) * v) * r, y: y + (sin(a) * u + cos(a) * v) * r)
            }
        }
    }

    static func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> [CGPoint] { oval(x, y, r, r) }
    /// Where a level line goes in and out of a shape, from the left.
    static func across(_ shape: [CGPoint], _ y: CGFloat) -> [CGFloat] {
        shape.indices.compactMap { (i: Int) -> CGFloat? in
            let a = shape[i], b = shape[(i + 1) % shape.count]
            return (a.y <= y) == (b.y <= y) ? nil : a.x + (b.x - a.x) * (y - a.y) / (b.y - a.y)
        }.sorted()
    }
    static func oval(_ x: CGFloat, _ y: CGFloat, _ a: CGFloat, _ b: CGFloat, _ n: Int = 56) -> [CGPoint] {
        (0..<n).map { i in let t = CGFloat(i) * 2 * .pi / CGFloat(n); return CGPoint(x: x + cos(t) * a, y: y + sin(t) * b) }
    }
    /// A pointed leaf from one place to another, its widest half `fat` of its length.
    static func leaf(_ a: CGPoint, _ b: CGPoint, _ fat: CGFloat) -> [CGPoint] {
        let dx = b.x - a.x, dy = b.y - a.y
        func side(_ k: CGFloat) -> [CGPoint] { (0...12).map { i in let t = CGFloat(i) / 12, w = sin(t * .pi) * fat * k * (1.15 - 0.3 * t); return CGPoint(x: a.x + dx * t - dy * w, y: a.y + dy * t + dx * w) } }
        return side(1) + side(-1).reversed()
    }
    /// A line that changes thickness along its way, as a shape.
    static func ribbon(_ way: [CGPoint], _ half: (CGFloat) -> CGFloat) -> [CGPoint] {
        var a: [CGPoint] = [], b: [CGPoint] = []
        for i in way.indices {
            let p = way[max(0, i - 1)], q = way[min(way.count - 1, i + 1)], l = max(1e-9, hypot(q.x - p.x, q.y - p.y)), w = half(CGFloat(i) / CGFloat(way.count - 1))
            a.append(CGPoint(x: way[i].x - (q.y - p.y) / l * w, y: way[i].y + (q.x - p.x) / l * w))
            b.append(CGPoint(x: way[i].x + (q.y - p.y) / l * w, y: way[i].y - (q.x - p.x) / l * w))
        }
        return a + b.reversed()
    }
    static func ribbon(_ way: [CGPoint], at half: (CGPoint) -> CGFloat) -> [CGPoint] {
        way.map { CGPoint(x: $0.x, y: $0.y - half($0)) } + way.reversed().map { CGPoint(x: $0.x, y: $0.y + half($0)) }
    }
}
