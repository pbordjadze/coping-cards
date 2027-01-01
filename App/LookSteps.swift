import CardKit
import Foundation

/// What the exercise widgets are drawn with in each look: the box to breathe around, and the thing that goes around it and
/// keeps count. In points, like the other parts.
extension PageLook {
    /// How far in from the widget's edge the middle of the box's sides is.
    static let inset: CGFloat = 20

    /// The box, filling a widget this large. What moves starts at its bottom left.
    func breath(_ z: CGSize) -> [Stroke] {
        let w = z.width, h = z.height, q = Self.inset, d = dyes()
        var p = Painter(h, ground), r = Dice(83)
        let corners = [CGPoint(x: q, y: h - q), CGPoint(x: q, y: q), CGPoint(x: w - q, y: q), CGPoint(x: w - q, y: h - q)]
        switch self {
        case .cut:  // four strips, each over the one before
            for i in 0..<4 {
                let a = corners[i], b = corners[(i + 1) % 4], l = hypot(b.x - a.x, b.y - a.y), u = CGPoint(x: (b.x - a.x) / l, y: (b.y - a.y) / l), half: CGFloat = 6.5
                func at(_ along: CGFloat, _ side: CGFloat) -> CGPoint { CGPoint(x: a.x + u.x * along - u.y * side, y: a.y + u.y * along + u.x * side) }
                let strip = [at(-9, -half + r.next()), at(l + 9, -half - r.next()), at(l + 8 + r.next() * 3, half), at(-8 - r.next() * 3, half - r.next())]
                p.shape(strip.map { CGPoint(x: $0.x + 1, y: $0.y + 2.2) }, d.ink, 0.22)
                p.shape(strip, d.turn(i))
            }
        case .ink: for i in 0..<4 { p.shape(Painter.ribbon(Self.wander(corners[i], corners[(i + 1) % 4], 1.6, &r)) { (t: CGFloat) -> CGFloat in 5.2 - t * 3.6 }, d.ink, 0.85) }
        case .glow:
            for (k, a) in [(CGFloat(16), 0.05), (9, 0.10), (1.4, 0.7)] { p.line(Self.shut(corners), d.accent, h: k, a) }
            for i in 0..<4 {
                let a = corners[i], b = corners[(i + 1) % 4]
                for _ in 0..<46 { let t = r.next(), off = (r.next() + r.next() - 1) * 7, near = 1 - abs(off) / 7; p.dot(a.x + (b.x - a.x) * t + (i % 2 == 0 ? off : 0), a.y + (b.y - a.y) * t + (i % 2 == 0 ? 0 : off), 0.5 + near * 1.1 * r.next(), d.turn(Int(near * 2.9)), 0.3 + 0.6 * Double(near)) }
            }
        case .poster:  // a border of tiles
            let n = 9, s = (w - 2 * q) / CGFloat(n - 1), few = [Tint(0.843, 0.286, 0.196), Tint(0.082, 0.463, 0.467), Self.midnight, Tint(0.580, 0.780, 0.765)], cream = Tint(0.980, 0.925, 0.816), gold = Tint(0.925, 0.663, 0.180)
            var k = 0
            for row in 0..<n { for col in 0..<n where row == 0 || col == 0 || row == n - 1 || col == n - 1 {
                let x = q + (CGFloat(col) - 0.5) * s, y = q + (CGFloat(row) - 0.5) * s, back = few[(row + col) % 4]
                p.box(x, y, s + 0.3, s + 0.3, back)
                switch k % 3 {
                case 0: p.shape(Painter.circle(x + s / 2, y + s / 2, s * 0.34), (row + col) % 4 == 3 ? few[2] : cream)
                case 1: p.shape([CGPoint(x: x, y: y + s), CGPoint(x: x + s / 2, y: y), CGPoint(x: x + s, y: y + s)], gold)
                default: p.shape(Self.diamond(x + s / 2, y + s / 2, s * 0.42), (row + col) % 4 == 3 ? few[0] : cream)
                }
                k += 1
            } }
        case .pencil: for i in 0..<4 { for k in 0..<5 { let a = corners[i], b = corners[(i + 1) % 4], o = (CGFloat(k) - 2) * 1.7; p.line(Self.wander(CGPoint(x: a.x + (i % 2 == 0 ? o : 0), y: a.y + (i % 2 == 0 ? 0 : o)), CGPoint(x: b.x + (i % 2 == 0 ? o : 0), y: b.y + (i % 2 == 0 ? 0 : o)), 1.6, &r), d.turn(i), h: 1.8, 0.6) } }
        case .engraved:
            for (o, t) in [(CGFloat(-5), CGFloat(0.7)), (-2.5, 2), (2.5, 2), (5, 0.7)] { let c = [CGPoint(x: q + o, y: q + o), CGPoint(x: w - q - o, y: q + o), CGPoint(x: w - q - o, y: h - q - o), CGPoint(x: q + o, y: h - q - o)]; p.line(Self.shut(c), d.ink, h: t) }
            for c in corners { p.shape(Self.diamond(c.x, c.y, 11), d.paper); p.line(Self.shut(Self.diamond(c.x, c.y, 9)), d.ink, h: 1) }
        case .minarets:
            // the breath goes up one tower, over to the other, down it, and back along the roof
            tower(&p, CGPoint(x: q + 1, y: h - 12), h - 22, 0.012, 1)
            tower(&p, CGPoint(x: w - q - 1, y: h - 12), h - 22, -0.012, 1)
            p.box(0, h - 12, w, 12, ground)
            for y in [h - 12, h - 9.5] { p.line(Self.wander(CGPoint(x: -3, y: y), CGPoint(x: w + 3, y: y), 0.6, &r), d.ink, h: 0.9, 0.8) }
            hatch(&p, CGPoint(x: 2, y: h - 9), CGPoint(x: w - 2, y: h - 9), CGPoint(x: w - 6, y: h - 1), CGPoint(x: -2, y: h - 1), Int(w / 3.4), 0.6, 0.45)
            // a line strung between them
            p.line((0...16).map { k in let t = CGFloat(k) / 16; return CGPoint(x: q + 10 + (w - 2 * q - 20) * t, y: q + 9 + sin(t * .pi) * 5) }, d.ink, h: 0.8, 0.55)
        }
        return p.out
    }

    /// The small thing that goes around the box, and stands for each thing counted, within `s` by `s`.
    func marker(_ s: CGFloat) -> [Stroke] {
        let c = s / 2, d = dyes()
        var p = Painter(s, ground), r = Dice(5)
        switch self {
        case .cut:
            for (q, t) in [(CGFloat(0.46), Tint(0.933, 0.463, 0.286)), (0.29, Tint(0.969, 0.671, 0.361))] { p.shape(Painter.circle(c + s * 0.02, c + s * 0.06, s * q), d.ink, 0.25); p.shape(Painter.circle(c, c, s * q), t) }
        case .ink: p.shape(Painter.circle(c, c, s * 0.34), d.accent, 0.95); p.shape(Self.brushed(c, c, s * 0.43, s * 0.03, 1), d.accent, 0.9)
        case .glow: for (q, a) in [(CGFloat(0.5), 0.14), (0.42, 0.18), (0.33, 0.3)] { p.dot(c, c, s * q, d.accent, a) }; p.dot(c, c, s * 0.22, Tint(0.93, 1, 1), 1)
        case .poster:
            p.shape(Painter.circle(c, c, s * 0.48), d.turn(2))
            for k in 0..<8 { let a = CGFloat(k) * .pi / 4, q = s * (k % 2 == 0 ? 0.36 : 0.25), e = CGPoint(x: c + cos(a) * q, y: c + sin(a) * q); p.line([CGPoint(x: c, y: c), e], ground, h: s * 0.045); p.dot(e.x, e.y, s * 0.06, Tint(0.925, 0.663, 0.180), 1) }
        case .pencil:
            p.shape(Painter.circle(c, c, s * 0.40), ground)
            for k in 0..<18 { let a = CGFloat(k) * .pi / 9, q = s * (0.42 + 0.07 * r.next()); p.line([CGPoint(x: c + cos(a) * s * 0.1, y: c + sin(a) * s * 0.1), CGPoint(x: c + cos(a) * q, y: c + sin(a) * q)], d.turn(1), h: s * 0.085, 0.9) }
            p.dot(c, c, s * 0.15, Tint(0.97, 0.76, 0.20), 1)
        case .engraved:
            p.shape(Painter.circle(c, c, s * 0.46), d.ink)
            p.shape(Painter.circle(c, c, s * 0.39), ground)
            // in its last quarter
            for k in 0..<9 { let y = -0.34 + 0.085 * CGFloat(k), x = (0.39 * 0.39 - y * y).squareRoot(); p.line([CGPoint(x: c + s * (0.05 + y * y * 0.7), y: c + s * y), CGPoint(x: c + s * x, y: c + s * y)], d.ink, h: s * 0.045) }
        case .minarets: bird(&p, CGPoint(x: c, y: s * 0.86), s * 0.9)
        }
        return p.out
    }

    // MARK: Minarets, in graphite

    /// Strokes across a four-sided patch, from its first side to the one opposite, as a pencil shades.
    func hatch(_ p: inout Painter, _ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ d: CGPoint, _ n: Int, _ h: CGFloat, _ alpha: Double) {
        var r = Dice(UInt64(n * 7 + 3))
        for i in 0..<max(1, n) {
            let t = (CGFloat(i) + r.next() * 0.8) / CGFloat(n), u = r.next() * 0.12, v = 1 - r.next() * 0.15
            let s = CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t), e = CGPoint(x: d.x + (c.x - d.x) * t, y: d.y + (c.y - d.y) * t)
            p.line([CGPoint(x: s.x + (e.x - s.x) * u, y: s.y + (e.y - s.y) * u), CGPoint(x: s.x + (e.x - s.x) * v, y: s.y + (e.y - s.y) * v)], words, h: h, alpha * (0.6 + 0.5 * Double(r.next())))
        }
    }

    /// A pointed arch standing at `foot`, reaching `half` to each side.
    static func arch(_ foot: CGPoint, _ half: CGFloat, _ tall: CGFloat) -> [CGPoint] {
        let spring = max(0, tall - half * 1.6)
        let side = (0...8).map { (j: Int) -> CGPoint in let a = CGFloat(j) / 8 * .pi / 3; return CGPoint(x: half * (2 * cos(a) - 1), y: spring + (tall - spring) * sin(a) / 0.8660254) }
        return [CGPoint(x: foot.x - half, y: foot.y)] + side.map { CGPoint(x: foot.x - $0.x, y: foot.y - $0.y) } + side.reversed().map { CGPoint(x: foot.x + $0.x, y: foot.y - $0.y) } + [CGPoint(x: foot.x + half, y: foot.y)]
    }

    /// One tower, leaning a little, its foot at a place. `h` is one unit of the pencil's thickness.
    func tower(_ p: inout Painter, _ foot: CGPoint, _ tall: CGFloat, _ lean: CGFloat, _ h: CGFloat) {
        let t = tall, ink = words
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: foot.x + x * t + lean * y * y * t * 4, y: foot.y - y * t) }
        func over(_ a: CGPoint, _ b: CGPoint, _ w: CGFloat = 1, _ alpha: Double = 0.85) {
            // a line drawn past both its ends
            let dx = (b.x - a.x) * 0.06, dy = (b.y - a.y) * 0.03
            p.line([CGPoint(x: a.x - dx, y: a.y - dy), CGPoint(x: b.x + dx, y: b.y + dy)], ink, h: h * w, alpha)
        }
        // what is behind it doesn't show through
        p.shape([at(-0.09, 0), at(-0.09, 0.22), at(-0.065, 0.24), at(-0.05, 0.72), at(-0.06, 0.74), at(-0.06, 0.88), at(0, 0.96), at(0.06, 0.88), at(0.06, 0.74), at(0.05, 0.72), at(0.065, 0.24), at(0.09, 0.22), at(0.09, 0)], p.ground)
        // the block it stands on, and its door
        hatch(&p, at(-0.09, 0.22), at(-0.045, 0.22), at(-0.045, 0), at(-0.09, 0), 7, h * 0.6, 0.5)
        over(at(-0.09, 0), at(-0.09, 0.22)); over(at(0.09, 0), at(0.09, 0.22)); over(at(-0.10, 0.22), at(0.10, 0.22))
        p.shape(Self.arch(at(0, 0), 0.036 * t, 0.15 * t), ink, 0.72)
        // the shaft, and its net of tiles
        for k in 0..<7 { for j in 0...3 {
            let y = 0.28 + CGFloat(k) * 0.064, wide = 0.064 - 0.015 * (y - 0.24) / 0.48, x = (CGFloat(j) - (k % 2 == 0 ? 1.5 : 1)) * wide * 0.62
            guard abs(x) < wide else { continue }
            if k < 6 { for s: CGFloat in [-1, 1] where abs(x + s * wide * 0.31) < wide { p.line([at(x, y), at(x + s * wide * 0.31, y + 0.064)], ink, h: h * 0.5, 0.45) } }
            p.shape(Painter.circle(at(x, y).x, at(x, y).y, max(h * 0.9, t * 0.0085)), ink, 0.85)
        } }
        hatch(&p, at(-0.064, 0.25), at(-0.028, 0.25), at(-0.022, 0.72), at(-0.05, 0.72), 8, h * 0.55, 0.5)
        over(at(-0.065, 0.24), at(-0.05, 0.72)); over(at(0.065, 0.24), at(0.05, 0.72))
        over(at(-0.105, 0.245), at(0.105, 0.245), 1.2); over(at(-0.085, 0.725), at(0.085, 0.725), 1.2); over(at(-0.085, 0.745), at(0.085, 0.745), 0.8)
        // the room at the top, its arch, its dome
        over(at(-0.058, 0.745), at(-0.058, 0.88)); over(at(0.058, 0.745), at(0.058, 0.88)); over(at(-0.07, 0.88), at(0.07, 0.88), 1.1)
        p.line(Self.arch(at(0, 0.75), 0.034 * t, 0.115 * t), ink, h: h, 0.85)
        hatch(&p, at(-0.032, 0.84), at(0.0, 0.855), at(0.0, 0.755), at(-0.032, 0.755), 6, h * 0.6, 0.6)
        let dome = (0...14).map { (k: Int) -> CGPoint in let a = CGFloat.pi * CGFloat(k) / 14; return at(-0.06 * cos(a), 0.885 + 0.075 * sin(a)) }
        p.line(dome, ink, h: h * 1.1, 0.9)
        hatch(&p, at(-0.05, 0.915), at(-0.012, 0.955), at(-0.014, 0.89), at(-0.052, 0.89), 6, h * 0.6, 0.55)
        p.line([at(0, 0.96), at(0, 1)], ink, h: h, 0.9)
        p.line(Self.ring(at(0, 0.98).x, at(0, 0.98).y, max(h, t * 0.007)), ink, h: h * 0.7, 0.9)
    }

    /// A small bird on its feet, `s` from tail to beak.
    func bird(_ p: inout Painter, _ foot: CGPoint, _ s: CGFloat) {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: foot.x + x * s, y: foot.y - y * s) }
        let body = [at(-0.50, 0.34), at(-0.30, 0.44), at(-0.10, 0.60), at(0.08, 0.66), at(0.14, 0.80), at(0.27, 0.86), at(0.38, 0.79), at(0.50, 0.73), at(0.38, 0.69), at(0.34, 0.50), at(0.20, 0.30), at(-0.02, 0.22), at(-0.22, 0.26)]
        p.shape(body, ground)
        hatch(&p, at(-0.34, 0.42), at(0.10, 0.62), at(0.22, 0.32), at(-0.18, 0.27), 9, s * 0.035, 0.7)
        p.line(Self.shut(body), words, h: s * 0.055, 0.95)
        p.shape(Painter.circle(at(0.27, 0.77).x, at(0.27, 0.77).y, s * 0.035), words)
        for x in [CGFloat(0), 0.10] { p.line([at(x, 0.23), at(x + 0.02, 0)], words, h: s * 0.045, 0.95) }
    }

    /// Across the top: the two towers and the porch between them, one leaning as the other does.
    func towers(_ p: inout Painter) {
        let h = p.high, ink = words, roof = h * 0.80, line = max(0.0019, h * 0.0062)
        var r = Dice(23)
        // a cloud either side, only shaded
        for (x, y, s) in [(CGFloat(0.07), CGFloat(0.34), CGFloat(1)), (0.945, 0.46, 1.1)] {
            for k in 0..<30 { let t = CGFloat(k) / 29 * 2 - 1, up = (1 - t * t) * h * 0.11 * s * (0.75 + 0.25 * sin(t * 9)); p.line([CGPoint(x: x + t * 0.065 * s + up * 0.5, y: y * h - up), CGPoint(x: x + t * 0.065 * s, y: y * h + 0.1 * up)], ink, h: line * 0.5, 0.16 + 0.22 * Double(r.next())) }
        }
        // the moon between them, the one thing in colour
        let crescent = Painter.crescent(0.5, h * 0.24, h * 0.135)
        p.shape(crescent, Self.gold, 0.75)
        for k in 0..<2 { p.line((crescent + [crescent[0]]).map { CGPoint(x: $0.x + 0.0012 * CGFloat(k), y: $0.y - 0.001 * CGFloat(k)) }, ink, h: line * (k == 0 ? 0.9 : 0.5), k == 0 ? 0.85 : 0.5) }
        for (x, y, s) in [(CGFloat(0.405), CGFloat(0.15), CGFloat(0.045)), (0.605, 0.12, 0.035), (0.585, 0.48, 0.028)] { let star = Painter.star(x, y * h, s * h * 1.5); p.line(star + [star[0]], ink, h: line * 0.7, 0.8) }
        // the porch: its roof, its great arch, and the small ones beside it
        hatch(&p, CGPoint(x: 0.13, y: roof + h * 0.02), CGPoint(x: 0.87, y: roof + h * 0.02), CGPoint(x: 0.865, y: roof + h * 0.07), CGPoint(x: 0.125, y: roof + h * 0.07), 110, line * 0.6, 0.5)
        for (a, b, y) in [(CGFloat(0.10), CGFloat(0.90), roof), (0.12, 0.88, roof + h * 0.022)] { p.line([CGPoint(x: a, y: y), CGPoint(x: b, y: y + 0.001)], ink, h: line, 0.85) }
        for x in [CGFloat(0.125), 0.875] { p.line([CGPoint(x: x, y: roof - h * 0.02), CGPoint(x: x, y: h)], ink, h: line, 0.8) }
        for x in [CGFloat(0.20), 0.27, 0.34, 0.66, 0.73, 0.80] {
            let a = Self.arch(CGPoint(x: x, y: h * 1.02), 0.021, h * 0.12)
            p.line(a, ink, h: line * 0.8, 0.7)
            hatch(&p, CGPoint(x: x - 0.018, y: h * 0.94), CGPoint(x: x + 0.004, y: h * 0.93), CGPoint(x: x + 0.004, y: h), CGPoint(x: x - 0.018, y: h), 6, line * 0.5, 0.5)
        }
        p.line(Self.arch(CGPoint(x: 0.5, y: h * 1.02), 0.085, h * 0.17), ink, h: line, 0.9)
        p.line(Self.arch(CGPoint(x: 0.5, y: h * 1.02), 0.073, h * 0.145), ink, h: line * 0.6, 0.7)
        hatch(&p, CGPoint(x: 0.44, y: h * 0.93), CGPoint(x: 0.52, y: h * 0.91), CGPoint(x: 0.52, y: h), CGPoint(x: 0.44, y: h), 16, line * 0.6, 0.55)
        // both lean the one way: shake one and the other answers
        tower(&p, CGPoint(x: 0.27, y: roof), h * 0.76, 0.022, line)
        tower(&p, CGPoint(x: 0.73, y: roof), h * 0.76, 0.022, line)
        // the bell in the second
        let bell = CGPoint(x: 0.73 + 0.022 * 0.64 * h * 0.76 * 4, y: roof - h * 0.76 * 0.80)
        for s: CGFloat in [-1, 1] { for k: CGFloat in [-1, 0, 1] { p.line([CGPoint(x: bell.x + s * h * 0.075, y: bell.y + k * h * 0.035), CGPoint(x: bell.x + s * h * 0.125, y: bell.y + k * h * 0.06)], ink, h: line * 0.8, 0.7) } }
        for (x, s) in [(CGFloat(0.395), CGFloat(0.075)), (0.44, 0.06), (0.60, 0.07)] { bird(&p, CGPoint(x: x, y: roof), h * s) }
        for (x, y) in [(CGFloat(0.42), CGFloat(0.36)), (0.47, 0.44), (0.60, 0.34)] { let s = h * 0.035; p.line([CGPoint(x: x - s, y: y * h - s * 0.5), CGPoint(x: x - s * 0.4, y: y * h - s * 0.6), CGPoint(x: x, y: y * h), CGPoint(x: x + s * 0.4, y: y * h - s * 0.6), CGPoint(x: x + s, y: y * h - s * 0.5)], ink, h: line * 0.9, 0.75) }
    }
}
