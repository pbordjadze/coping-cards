import CardKit
import Foundation

/// The colours a page is drawn with: its look's own, or what was chosen instead.
struct Dyes: Equatable {
    var ink: Tint, accent: Tint, paper: Tint
    /// What its pieces take turns in.
    var all: [Tint]
    /// One colour chosen instead of the look's own.
    mutating func take(_ t: Tint) { accent = t; all = [t] }
    func turn(_ i: Int) -> Tint { all[((i % all.count) + all.count) % all.count] }
    /// What can be read on a colour.
    func on(_ t: Tint) -> Tint { t.light > 0.55 ? (ink.light < 0.5 ? ink : Tint(0.08, 0.08, 0.12)) : (paper.light > 0.5 ? paper.toward(Tint(1, 1, 1), 0.5) : Tint(1, 1, 1)) }
}

extension Tint {
    /// Some of the way to another colour.
    func toward(_ o: Tint, _ k: Float) -> Tint { Tint(r + (o.r - r) * k, g + (o.g - g) * k, b + (o.b - b) * k) }
}

/// What a look makes of the plain parts of a page: its lines, boxes, headings, scales and edges, each made the way its art
/// is. Everything here is in points, unlike the art, and the same every time it is drawn.
extension PageLook {
    var palette: [Tint] {
        switch self {
        case .cut: [Tint(0.70, 0.22, 0.14), Tint(0.122, 0.361, 0.365), Tint(0.66, 0.38, 0.04), Tint(0.478, 0.169, 0.235)]
        case .ink: [words]
        case .glow: [accent, Tint(0.45, 0.66, 1), Tint(0.72, 0.60, 1)]
        case .poster: [Tint(0.76, 0.20, 0.13), Tint(0.05, 0.40, 0.42), Tint(0.106, 0.165, 0.267)]
        case .pencil: [Tint(0.38, 0.28, 0.66), Tint(0.82, 0.22, 0.34), Tint(0.14, 0.45, 0.72), Tint(0.85, 0.42, 0.08), Tint(0.20, 0.50, 0.24)]
        case .engraved, .minarets: [accent]
        }
    }
    /// Its dyes on its own paper, or on white paper to print.
    func dyes(printed: Bool = false) -> Dyes {
        guard printed else { return Dyes(ink: words, accent: accent, paper: ground, all: palette) }
        return Dyes(ink: dark ? Tint(0, 0, 0) : words, accent: self.printed, paper: Tint(1, 1, 1), all: dark ? palette.map { $0.toward(self.printed, 0.85) } : palette)
    }

    /// Whether its headings stand on a solid piece of its colour.
    var solid: Bool { self == .cut || self == .poster }

    // MARK: Lines

    /// A line to write on, its middle at nothing and up to `s` of its height either side.
    func rule(_ w: CGFloat, _ s: CGFloat, _ i: Int, _ d: Dyes) -> [Stroke] {
        var p = Painter(s, d.paper), r = Dice(UInt64(truncatingIfNeeded: i &+ 7))
        switch self {
        case .cut:  // a thin strip, not cut quite straight
            let n = 7, low = (0...n).map { CGPoint(x: w * CGFloat($0) / CGFloat(n), y: 1 + r.next() * 1.1) }
            let strip = [CGPoint(x: 0, y: -1.1), CGPoint(x: w, y: -0.9)] + low.reversed()
            p.shape(strip.map { CGPoint(x: $0.x + 0.6, y: $0.y + 1.3) }, d.ink, 0.13)
            p.shape(strip, d.turn(i).toward(d.paper, 0.42))
        case .ink:
            let way = Self.wander(CGPoint(x: 0, y: 0), CGPoint(x: w, y: 0), 0.5, &r), thick = 1.0 + r.next() * 0.5
            p.shape(Painter.ribbon(way) { (t: CGFloat) -> CGFloat in let down: CGFloat = thick * (1 - t * 0.72) + 0.14; return down * min(1, t * 30 + 0.35) }, d.ink, 0.62)
        case .glow:
            p.line([CGPoint(x: 0, y: 0), CGPoint(x: w, y: 0)], d.accent, h: 1, 0.34)
            var x = r.next() * 12
            while x < w { let near = r.next(); p.dot(x, (r.next() - 0.5) * 3, 0.5 + near * 0.8, d.turn(Int(near * 9)), 0.35 + 0.6 * Double(near)); x += 5 + r.next() * 15 }
        case .poster:
            p.box(0, -0.8, w, 1.7, d.ink)
            p.shape(Painter.circle(w - 3.2, 0, 3.2), d.turn(i))
        case .pencil:
            for k in 0..<2 { p.line(Self.wander(CGPoint(x: r.next() * 3, y: CGFloat(k) * 0.9 - 0.4), CGPoint(x: w - r.next() * 4, y: CGFloat(k) * 0.5), 0.9, &r), d.turn(i), h: 1, k == 0 ? 0.75 : 0.4) }
        case .minarets:  // drawn past its ends, and once more beside itself
            p.line(Self.wander(CGPoint(x: -3 - r.next() * 2, y: 0), CGPoint(x: w + 2, y: 0.3), 0.5, &r), d.ink, h: 1, 0.7)
            p.line(Self.wander(CGPoint(x: r.next() * 9, y: 0.9), CGPoint(x: w - r.next() * 30, y: -0.5), 0.6, &r), d.ink, h: 0.7, 0.4)
        case .engraved:
            p.box(0, -1, w, 1.3, d.ink, 0.8)
            p.box(0, 1.5, w, 0.6, d.ink, 0.7)
        }
        return p.out
    }

    // MARK: Boxes to tick

    /// Within `s` by `s`.
    func box(_ s: CGFloat, _ i: Int, _ d: Dyes) -> [Stroke] {
        var p = Painter(s, d.paper), r = Dice(UInt64(truncatingIfNeeded: i &+ 31))
        let c = s / 2, tint = d.turn(i)
        func square(_ q: CGFloat, _ turn: CGFloat) -> [CGPoint] { (0..<4).map { (k: Int) -> CGPoint in
            let a: CGFloat = turn + .pi / 4 + CGFloat(k) * .pi / 2, far: CGFloat = q * 1.4142
            return CGPoint(x: c + cos(a) * far, y: c + sin(a) * far)
        } }
        switch self {
        case .cut:
            let turn = (r.next() - 0.5) * 0.28, out = square(s * 0.52, turn)
            p.shape(out.map { CGPoint(x: $0.x + 0.8, y: $0.y + 1.6) }, d.ink, 0.2)
            p.shape(out, tint)
            p.shape(square(s * 0.33, turn * 0.3), d.paper.toward(Tint(1, 1, 1), 0.7))
        case .ink: p.shape(Self.brushed(c, c, s * 0.48, s * 0.075, 4 + r.next() * 1.4), d.ink, 0.85)
        case .glow:
            for (k, a) in [(s * 0.34, 0.07), (s * 0.20, 0.12)] { p.line(Self.ring(c, c, s * 0.42), tint, h: k, a) }
            p.line(Self.ring(c, c, s * 0.42), tint, h: 1.3)
        case .poster:
            switch abs(i) % 3 {
            case 0: p.shape(Painter.circle(c, c, s * 0.56), tint); p.shape(Painter.circle(c, c, s * 0.36), d.paper.toward(Tint(1, 1, 1), 0.6))
            case 1: p.shape(square(s * 0.5, 0), tint); p.shape(square(s * 0.31, 0), d.paper.toward(Tint(1, 1, 1), 0.6))
            default: p.shape(square(s * 0.48, .pi / 4), tint); p.shape(square(s * 0.29, .pi / 4), d.paper.toward(Tint(1, 1, 1), 0.6))
            }
        case .pencil:
            for k in 0..<2 {
                let q = square(s * (0.45 + 0.05 * CGFloat(k)), (r.next() - 0.5) * 0.16)
                for j in 0..<4 { p.line(Self.wander(q[j], q[(j + 1) % 4], 0.5, &r), tint, h: 1.3, k == 0 ? 0.9 : 0.5) }
            }
        case .minarets:  // a doorway
            let door = Self.arch(CGPoint(x: c, y: s), s * 0.43, s * 1.08)
            p.shape(door, d.paper.toward(Tint(1, 1, 1), 0.5))
            p.line(door, d.ink, h: 1.1, 0.85)
            p.line(door.map { CGPoint(x: $0.x + 0.7, y: $0.y - 0.6) }, d.ink, h: 0.6, 0.5)
            p.line([CGPoint(x: -1.5, y: s), CGPoint(x: s + 2, y: s + 0.3)], d.ink, h: 1.1, 0.85)
        case .engraved:
            p.line(Self.shut(square(s * 0.5, 0)), d.ink, h: 1.2)
            p.line(Self.shut(square(s * 0.36, 0)), d.ink, h: 0.6)
        }
        return p.out
    }

    // MARK: Headings

    /// The colour behind a heading, where its look has one.
    func behind(title: Bool, _ i: Int, _ d: Dyes) -> Tint { title && self == .poster ? d.turn(2) : title ? d.accent : d.turn(i) }

    /// What a heading or a title stands on. `long` is about how wide its words are.
    func heading(_ z: CGSize, title: Bool, long: CGFloat, _ i: Int, _ d: Dyes) -> [Stroke] {
        let w = z.width, h = z.height, l = min(w, long)
        var p = Painter(h, d.paper), r = Dice(UInt64(truncatingIfNeeded: i &+ 53))
        let tint = behind(title: title, i, d)
        switch self {
        case .cut:
            // a strip with a notch in its end, and another showing from under it
            let back = d.turn(i + 2), lean = (r.next() - 0.5) * 3
            func strip(_ x: CGFloat, _ y: CGFloat, _ end: CGFloat) -> [CGPoint] { [CGPoint(x: x, y: y + 1), CGPoint(x: end, y: y + lean), CGPoint(x: end - min(14, h * 0.26), y: y + h / 2), CGPoint(x: end - 1, y: y + h - 1), CGPoint(x: x + 1.5, y: y + h)] }
            let end = title ? w : min(w, l + h * 1.1)
            for (x, y, e, t) in [(CGFloat(4), CGFloat(3.5), end + (title ? 0 : 5), back), (0, 0, end - (title ? 5 : 0), tint)] {
                p.shape(strip(x, y, e).map { CGPoint(x: $0.x + 1, y: $0.y + 2) }, d.ink, 0.18)
                p.shape(strip(x, y, e), t)
            }
        case .ink:
            let at = title ? (w - l * 0.7) / 2 : 0, e = title ? at + l * 0.7 : min(w, l * 0.9), half = title ? 3.4 : 2.0
            p.shape(Painter.ribbon(Self.wander(CGPoint(x: at, y: h - half), CGPoint(x: e, y: h - half * 1.5), 1.3, &r)) { (t: CGFloat) -> CGFloat in let k: CGFloat = t < 0.08 ? 0.45 + t * 7 : 1.04 - t * 0.9; return half * k }, d.accent, 0.85)
            // where the brush ran dry
            for k in 0..<3 { let y = h - half * (0.7 + 0.5 * CGFloat(k)); p.line([CGPoint(x: e * (0.9 + 0.02 * CGFloat(k)) + at * 0.1, y: y), CGPoint(x: e + 6 + 7 * r.next(), y: y - 0.6)], d.accent, h: 0.6, 0.5) }
        case .glow:
            // a fish going by under it, and the light it leaves
            let e = title ? min(w - 8, l * 0.9 + 30) : min(w - 8, l + 14), y = h - 3
            let way = (0...24).map { k -> CGPoint in let t = CGFloat(k) / 24; return CGPoint(x: e * t, y: y - sin(t * 5) * (title ? 2.4 : 1.4)) }
            p.shape(Painter.ribbon(way) { (t: CGFloat) -> CGFloat in t * (title ? 4.5 : 3) }, d.accent, 0.16)
            p.shape(Painter.ribbon(way) { (t: CGFloat) -> CGFloat in t * (title ? 1.7 : 1.1) }, d.accent, 0.9)
            p.glow(way[24].x, way[24].y, title ? 2.2 : 1.6, d.accent.toward(d.ink, 0.5), 0.9)
            for _ in 0..<Int(e / 9) { let x = r.next() * e; p.dot(x, y + (r.next() - 0.5) * 7, 0.4 + r.next() * 0.7, d.turn(Int(r.next() * 3)), 0.3 + 0.5 * Double(r.next())) }
        case .poster:
            p.box(0, 0, w, h, tint)
            // quarter rounds at its end, as in the tiles
            let rows = max(2, (h / (w * 0.09)).rounded()), q = title ? h / rows : h, gold = d.all.count > 1 ? Tint(0.925, 0.663, 0.180) : d.paper, sky = d.all.count > 1 ? Tint(0.580, 0.780, 0.765) : d.paper
            func wedge(_ x: CGFloat, _ y: CGFloat, _ k: Int, _ size: CGFloat) -> [CGPoint] {
                [CGPoint(x: x, y: y)] + (0...14).map { (j: Int) -> CGPoint in let a: CGFloat = (CGFloat(j) / 14 + CGFloat(k)) * .pi / 2; return CGPoint(x: x + cos(a) * size, y: y + sin(a) * size) }
            }
            if title {
                for row in 0..<Int(rows) {
                    let y = CGFloat(row) * q, even = row % 2 == 0
                    p.shape(wedge(even ? w : w - q, y, even ? 1 : 0, q), even ? gold : sky)
                    p.shape(wedge(even ? w - 2 * q : w - q, y, even ? 0 : 1, q), even ? d.turn(0) : gold)
                }
            } else { p.shape(wedge(w, 0, 1, q), gold); p.shape(wedge(w, 0, 1, q * 0.5), d.turn(i + 1)) }
        case .pencil:
            if title {
                // underlined in every pencil in the box
                for (k, t) in (d.all.count > 1 ? Array(d.all.prefix(4)) : [tint, tint]).enumerated() { p.line(Self.wander(CGPoint(x: r.next() * 5, y: h - 8 + CGFloat(k) * 2.4), CGPoint(x: min(w, l + 8 + r.next() * 16), y: h - 9 + CGFloat(k) * 2.6), 1.4, &r), t, h: 1.7, 0.8) }
            } else {
                // coloured over, back and forth
                let e = min(w, l + 10), yellow = d.all.count > 1 ? Tint(0.99, 0.82, 0.22) : tint
                var x: CGFloat = -2, way: [CGPoint] = [], up = true
                while x < e { way.append(CGPoint(x: x + (up ? h * 0.35 : 0), y: up ? h * 0.10 + r.next() * 3 : h * 0.94 - r.next() * 3)); x += 2.1 + r.next() * 1.0; up.toggle() }
                p.line(way, yellow, h: 2.1, 0.5)
            }
        case .minarets:
            if title {
                // the towers' zigzag band, between two lines
                let e = min(w, l + 34), x0 = (w - e) / 2, n = Int(e / 9)
                for y in [h - 11, h - 1] { p.line(Self.wander(CGPoint(x: x0 - 5, y: y), CGPoint(x: x0 + e + 6, y: y - 0.5), 0.7, &r), d.ink, h: 1.2, 0.85) }
                p.line((0...n * 2).map { k in CGPoint(x: x0 + e * CGFloat(k) / CGFloat(n * 2), y: k % 2 == 0 ? h - 2 : h - 9.5) }, d.ink, h: 0.8, 0.65)
                for k in 0..<n { p.dot(x0 + e * (CGFloat(k) + 0.5) / CGFloat(n), h - 3.6, 1.1, d.ink, 0.8) }
            } else {
                for (y, a) in [(h - 3, 0.85), (h - 0.8, 0.5)] { p.line(Self.wander(CGPoint(x: -4, y: y), CGPoint(x: min(w, l + 12), y: y), 0.6, &r), d.ink, h: 1.1, a) }
            }
        case .engraved:
            if title {
                for (y, t) in [(CGFloat(0), CGFloat(2)), (3.4, 0.7), (h - 4.1, 0.7), (h - 2, 2)] { p.box(0, y, w, t, d.ink) }
                for y in [1.9, h - 2.1] { p.shape(Self.diamond(w / 2, y, 7), d.paper); p.shape(Self.diamond(w / 2, y, 4.6), d.accent) }
            } else {
                let side = (w - l) / 2 - 12
                if side > 16 {
                    for k: CGFloat in [-1, 1] {
                        let near = w / 2 + k * (l / 2 + 12), far = k < 0 ? 0 : w
                        p.shape([CGPoint(x: near, y: h / 2 - 1), CGPoint(x: near, y: h / 2 + 1), CGPoint(x: far, y: h / 2)], d.ink)
                        p.shape(Self.diamond(near, h / 2, 3.4), d.accent)
                    }
                } else { p.box(0, h - 1, w, 1, d.ink) }
            }
        }
        return p.out
    }

    // MARK: Scales

    /// One number's place on a scale from 0 to 10, within `s` by `s`.
    func notch(_ s: CGFloat, _ n: Int, on: Bool, _ d: Dyes) -> [Stroke] {
        var p = Painter(s, d.paper), r = Dice(UInt64(truncatingIfNeeded: n &+ 97))
        let c = s / 2, tint = step(n, d), up = Double(n) / 10
        switch self {
        case .cut:
            let round = Painter.circle(c, c, s * (on ? 0.52 : 0.46))
            p.shape(round.map { CGPoint(x: $0.x + 0.6, y: $0.y + 1.5) }, d.ink, 0.2)
            p.shape(round, on ? tint : tint.toward(d.paper, 0.62))
        case .ink:
            if on { p.shape(Painter.circle(c, c, s * 0.46), d.ink, 0.9) } else { p.shape(Painter.circle(c, c, s * 0.40), d.ink, 0.02 + 0.20 * up) }
            p.shape(Self.brushed(c, c, s * 0.47, s * 0.045, 4 + r.next() * 2), d.ink, 0.8)
        case .glow:
            if on { for k: CGFloat in [0.66, 0.58, 0.52] { p.shape(Painter.circle(c, c, s * k), d.accent, 0.16) }; p.shape(Painter.circle(c, c, s * 0.46), d.accent) } else {
                p.shape(Painter.circle(c, c, s * 0.46), d.accent, 0.03 + 0.34 * up)
                p.line(Self.ring(c, c, s * 0.45), d.accent, h: 1, 0.35 + 0.5 * up)
            }
        case .poster:
            let fill = on ? tint : tint.toward(d.paper, 0.60)
            if n % 2 == 0 { p.box(s * 0.04, s * 0.04, s * 0.92, s * 0.92, fill) } else { p.shape(Painter.circle(c, c, s * 0.48), fill) }
        case .pencil:
            var way: [CGPoint] = []
            let q = s * 0.42, lines = on ? 11 : 6
            for k in 0...lines { let x = -q + 2 * q * CGFloat(k) / CGFloat(lines), y = (q * q - min(q * q, x * x)).squareRoot(); way.append(CGPoint(x: c + x, y: c + (k % 2 == 0 ? y : -y))) }
            p.line(way, tint, h: on ? 3 : 1.5, on ? 0.95 : 0.24)
            for k in 0..<2 { p.line(Self.ring(c + (r.next() - 0.5), c + (r.next() - 0.5), s * (0.44 + 0.025 * CGFloat(k))), tint, h: 1.2, 0.8) }
        case .minarets:  // shaded deeper as it climbs
            if on { p.shape(Painter.circle(c, c, s * 0.46), d.ink, 0.92) } else if n > 0 {
                for k in 0..<(n + 1) { let x = (CGFloat(k) + 0.5) / CGFloat(n + 1) * 2 - 1, y = (1 - x * x).squareRoot() * 0.42; p.line([CGPoint(x: c + x * s * 0.42 + 1, y: c - y * s), CGPoint(x: c + x * s * 0.42 - 1, y: c + y * s)], d.ink, h: 0.7, 0.3) }
            }
            for k in 0..<2 { p.line(Self.ring(c + (r.next() - 0.5) * 1.2, c + (r.next() - 0.5) * 1.2, s * 0.46), d.ink, h: 0.8, k == 0 ? 0.85 : 0.5) }
        case .engraved:
            if on { p.shape(Painter.circle(c, c, s * 0.46), d.ink) }
            p.line(Self.ring(c, c, s * 0.46), d.ink, h: 1)
            if !on { p.line(Self.ring(c, c, s * 0.38), d.ink, h: 0.5, 0.8) }
        }
        return p.out
    }
    /// The colour of a step, where a look climbs through its colours.
    private func step(_ n: Int, _ d: Dyes) -> Tint {
        guard d.all.count > 1 else { return d.accent }
        switch self {
        case .cut: let t = Float(n) / 10; return t < 0.5 ? d.all[1].toward(d.all[2], t * 2) : d.all[2].toward(d.all[3], t * 2 - 1)
        case .poster, .pencil: return d.turn(n)
        default: return d.accent
        }
    }
    /// What its number is written in.
    func number(_ n: Int, on: Bool, _ d: Dyes) -> Tint {
        guard on else { return d.ink }
        switch self { case .cut, .poster: return d.on(step(n, d)); case .pencil: return d.on(step(n, d)); case .glow: return d.on(d.accent); case .ink, .engraved, .minarets: return d.on(d.ink) }
    }

    // MARK: Around things

    /// The edge of a table or a box.
    func border(_ z: CGSize, _ d: Dyes) -> [Stroke] {
        var p = Painter(z.height, d.paper), r = Dice(71)
        let w = z.width, h = z.height
        func box(_ q: CGFloat) -> [CGPoint] { [CGPoint(x: q, y: q), CGPoint(x: w - q, y: q), CGPoint(x: w - q, y: h - q), CGPoint(x: q, y: h - q)] }
        switch self {
        case .cut:
            p.line(Self.shut(box(1).map { CGPoint(x: $0.x + 0.6, y: $0.y + 1.4) }), d.ink, h: 2.4, 0.15)
            p.line(Self.shut(box(1)), d.turn(1), h: 2.4)
        case .ink:  // above and below only
            for y in [CGFloat(1.5), h - 1.5] { p.shape(Painter.ribbon(Self.wander(CGPoint(x: 0, y: y), CGPoint(x: w, y: y), 0.8, &r)) { (t: CGFloat) -> CGFloat in 2.0 - t * 1.5 }, d.ink, 0.85) }
        case .glow: for (k, a) in [(CGFloat(7), 0.06), (4, 0.10), (1.2, 0.9)] { p.line(Self.shut(box(1)), d.accent, h: k, a) }
        case .poster: p.line(Self.shut(box(1)), d.ink, h: 2.2)
        case .pencil: for _ in 0..<2 { let q = box(1.5); for j in 0..<4 { p.line(Self.wander(CGPoint(x: q[j].x + r.next() - 0.5, y: q[j].y + r.next() - 0.5), q[(j + 1) % 4], 1, &r), d.turn(j), h: 1.3, 0.7) } }
        case .minarets:  // four lines, each past the next
            let q = box(1)
            for j in 0..<4 { let a = q[j], b = q[(j + 1) % 4], x: CGFloat = j % 2 == 0 ? (b.x > a.x ? 4 : -4) : 0, y: CGFloat = j % 2 == 1 ? (b.y > a.y ? 4 : -4) : 0; p.line(Self.wander(CGPoint(x: a.x - x, y: a.y - y), CGPoint(x: b.x + x, y: b.y + y), 0.6, &r), d.ink, h: 1.1, 0.8) }
        case .engraved: p.line(Self.shut(box(0.8)), d.ink, h: 1.6); p.line(Self.shut(box(3.6)), d.ink, h: 0.6)
        }
        return p.out
    }

    /// What is in the paper itself, faint, for a page this large. Nothing printed has it.
    func grain(_ z: CGSize) -> [Stroke] {
        var p = Painter(z.height, ground), r = Dice(13)
        let w = z.width, h = z.height
        func many(_ each: CGFloat) -> Int { min(900, Int(w * h / each)) }
        switch self {
        case .cut:  // flecks and fibres
            for k in 0..<many(900) { let x = r.next() * w, y = r.next() * h, a = r.next() * .pi, l = 2 + r.next() * 6; p.line([CGPoint(x: x, y: y), CGPoint(x: x + cos(a) * l, y: y + sin(a) * l)], k % 3 == 0 ? Tint(1, 1, 1) : accent, h: 0.7, k % 3 == 0 ? 0.55 : 0.13) }
        case .ink:  // long hairs, as in rice paper
            for _ in 0..<many(3200) {
                let x = r.next() * w, y = r.next() * h, a = r.next() * .pi * 2, l = 10 + r.next() * 26, bow = (r.next() - 0.5) * 14
                p.line((0...6).map { k in let t = CGFloat(k) / 6, b = sin(t * .pi) * bow; return CGPoint(x: x + cos(a) * l * t - sin(a) * b, y: y + sin(a) * l * t + cos(a) * b) }, words, h: 0.5, 0.11)
            }
        case .glow: for _ in 0..<many(1500) { let near = r.next(); p.dot(r.next() * w, r.next() * h, 0.4 + near * 0.7, near > 0.8 ? accent : Tint(0.45, 0.66, 1), 0.10 + 0.24 * Double(near)) }
        case .poster: break
        case .pencil:  // a dot grid, as in a sketchbook
            let gap: CGFloat = max(16, (w * h / 2600).squareRoot())
            for row in 0...Int(h / gap) { for col in 0...Int(w / gap) { p.shape(Self.square(CGFloat(col) * gap + gap / 2, CGFloat(row) * gap + gap / 2, 0.7), Tint(0.30, 0.42, 0.66), 0.32) } }
        case .minarets: for k in 0..<many(420) { p.shape(Self.square(r.next() * w, r.next() * h, 0.35 + r.next() * 0.3), k % 2 == 0 ? Tint(1, 1, 1) : words, k % 2 == 0 ? 0.5 : 0.13) }  // tooth
        case .engraved: for k in 0..<Int(h / 5) { p.box(0, CGFloat(k) * 5, w, 0.5, words, 0.055) }
        }
        return p.out
    }

    /// Round the edge of the whole page, where a look has that.
    func edge(_ z: CGSize, from top: CGFloat, _ d: Dyes) -> [Stroke] {
        guard self == .engraved else { return [] }
        var p = Painter(z.height, d.paper)
        for (q, t) in [(CGFloat(8), CGFloat(1.5)), (11.5, 0.6)] { p.line(Self.shut([CGPoint(x: q, y: top + q), CGPoint(x: z.width - q, y: top + q), CGPoint(x: z.width - q, y: z.height - q), CGPoint(x: q, y: z.height - q)]), d.ink, h: t) }
        for x in [CGFloat(10), z.width - 10] { for y in [top + 10, z.height - 10] { p.shape(Self.diamond(x, y, 8), d.paper); p.shape(Self.diamond(x, y, 5.4), d.accent) } }
        return p.out
    }

    /// A square to start something from: what Create's buttons stand on.
    func tile(_ z: CGSize, _ i: Int, _ d: Dyes) -> [Stroke] {
        var p = Painter(z.height, d.paper), r = Dice(UInt64(truncatingIfNeeded: i &+ 113))
        let w = z.width, h = z.height, tint = d.turn(i)
        switch self {
        case .cut:
            func sheet(_ q: CGFloat) -> [CGPoint] { let j = { (r.next() - 0.5) * 5 }; return [CGPoint(x: q + j(), y: q + j()), CGPoint(x: w - q + j(), y: q + j()), CGPoint(x: w - q + j(), y: h - q + j()), CGPoint(x: q + j(), y: h - q + j())] }
            for (q, t) in [(CGFloat(2), d.turn(i + 2)), (4, tint)] {
                let s = sheet(q)
                for (o, a) in [(CGFloat(5), 0.07), (3, 0.10), (1.5, 0.12)] { p.shape(s.map { CGPoint(x: $0.x + o * 0.4, y: $0.y + o) }, d.ink, a) }
                p.shape(s, t)
            }
        case .ink:
            p.shape(Self.brushed(w / 2, h * 0.345, min(w, h) * 0.235, 2.8, 3.6 + CGFloat(i) * 0.9), d.ink, 0.85)
            p.shape(Painter.ribbon(Self.wander(CGPoint(x: w * 0.12, y: h - 3), CGPoint(x: w * 0.9, y: h - 3), 1, &r)) { (t: CGFloat) -> CGFloat in 1.7 - t * 1.4 }, d.ink, 0.55)
        case .glow:
            let q = Self.rounded(w, h, 3, 22)
            p.shape(q, tint, 0.09)
            for (k, a) in [(CGFloat(9), 0.05), (5, 0.10), (1.4, 0.95)] { p.line(Self.shut(q), tint, h: k, a) }
            for _ in 0..<16 { p.dot(8 + r.next() * (w - 16), 8 + r.next() * (h - 16), 0.5 + r.next(), tint, 0.25 + 0.5 * Double(r.next())) }
        case .poster:
            p.box(0, 0, w, h, tint)
            let gold = Tint(0.925, 0.663, 0.180), q = h * 0.40, right = i % 2 == 0, x = right ? w : 0, turn: CGFloat = right ? 1 : 0
            p.shape([CGPoint(x: x, y: 0)] + (0...16).map { (k: Int) -> CGPoint in let a: CGFloat = (CGFloat(k) / 16 + turn) * .pi / 2; return CGPoint(x: x + cos(a) * q, y: sin(a) * q) }, i % 3 == 1 ? d.turn(i + 2) : gold)
            p.shape([CGPoint(x: x, y: 0)] + (0...16).map { (k: Int) -> CGPoint in let a: CGFloat = (CGFloat(k) / 16 + turn) * .pi / 2; return CGPoint(x: x + cos(a) * q * 0.5, y: sin(a) * q * 0.5) }, d.paper)
        case .pencil:
            var x: CGFloat = 4, way: [CGPoint] = [], up = true
            while x < w + h * 0.4 { let a = up ? CGPoint(x: x, y: 6 + r.next() * 4) : CGPoint(x: x - h * 0.4, y: h - 6 - r.next() * 4); way.append(CGPoint(x: min(max(a.x, 6 + r.next() * 3), w - 6 - r.next() * 3), y: a.y)); x += 3.4 + r.next() * 1.6; up.toggle() }
            p.line(way, tint, h: 2, 0.22)
            for _ in 0..<2 { let q = [CGPoint(x: 3, y: 3), CGPoint(x: w - 3, y: 3), CGPoint(x: w - 3, y: h - 3), CGPoint(x: 3, y: h - 3)]; for j in 0..<4 { p.line(Self.wander(CGPoint(x: q[j].x + 2 * r.next() - 1, y: q[j].y + 2 * r.next() - 1), q[(j + 1) % 4], 1.6, &r), tint, h: 1.8, 0.75) } }
        case .minarets:  // a niche, its corners shaded
            let frame = [CGPoint(x: 4, y: 4), CGPoint(x: w - 4, y: 4), CGPoint(x: w - 4, y: h - 4), CGPoint(x: 4, y: h - 4)]
            p.shape(frame, surface)
            hatch(&p, CGPoint(x: 5, y: 5), CGPoint(x: w * 0.44, y: 5), CGPoint(x: 8, y: h * 0.40), CGPoint(x: 5, y: h * 0.40), 22, 0.8, 0.5)
            hatch(&p, CGPoint(x: w * 0.56, y: 5), CGPoint(x: w - 5, y: 5), CGPoint(x: w - 5, y: h * 0.40), CGPoint(x: w - 8, y: h * 0.40), 22, 0.8, 0.5)
            let niche = Self.arch(CGPoint(x: w / 2, y: h - 4), w / 2 - 11, h - 13)
            p.shape(niche, surface)
            p.line(niche, d.ink, h: 1.3, 0.85)
            p.line(niche.map { CGPoint(x: w / 2 + ($0.x - w / 2) * 0.965, y: h - 4 + ($0.y - h + 4) * 0.955) }, d.ink, h: 0.7, 0.55)
            for j in 0..<4 { let a = frame[j], b = frame[(j + 1) % 4], x = (b.x - a.x) * 0.025, y = (b.y - a.y) * 0.03; p.line(Self.wander(CGPoint(x: a.x - x, y: a.y - y), CGPoint(x: b.x + x, y: b.y + y), 0.8, &r), d.ink, h: 1.2, 0.85) }
        case .engraved:
            let c: CGFloat = 12
            func ticket(_ q: CGFloat) -> [CGPoint] {
                let corners: [(CGFloat, CGFloat, CGFloat)] = [(q, q, 1), (w - q, q, 2), (w - q, h - q, 3), (q, h - q, 0)]
                return corners.flatMap { x, y, k in (0...8).map { (j: Int) -> CGPoint in let a: CGFloat = (k - CGFloat(j) / 8) * .pi / 2; return CGPoint(x: x + cos(a) * c, y: y + sin(a) * c) } }
            }
            p.shape(ticket(2), Tint(1, 0.99, 0.95), 0.55)
            p.line(Self.shut(ticket(2)), d.ink, h: 1.6)
            p.line(Self.shut(ticket(5.5)), d.ink, h: 0.6)
        }
        return p.out
    }
    /// What the words and pictures on a tile are drawn in.
    func onTile(_ i: Int, _ d: Dyes) -> Tint { solid ? d.on(d.turn(i)) : d.ink }

    // MARK: The foot of the page, in widths, like the art

    /// How tall it is.
    var footing: CGFloat { switch self { case .cut: 0.10; case .ink: 0.11; case .glow: 0.10; case .poster: 1 / 12; case .pencil: 0.10; case .engraved: 0.075; case .minarets: 0.10 } }

    func foot(on paper: Tint? = nil) -> [Stroke] {
        let h = footing
        var p = Painter(h, paper ?? ground), r = Dice(19)
        switch self {
        case .cut:
            p.sheet(p.hill(h * 0.50, h * 0.22, 1.2, 0.6), Tint(0.918, 0.635, 0.443))
            for (x, t) in [(CGFloat(0.84), CGFloat(-0.2)), (0.90, 0.15)] { frond(&p, CGPoint(x: x, y: h), t, h * 0.72, Tint(0.867, 0.667, 0.282)) }
            p.sheet(p.hill(h * 0.68, h * 0.18, 1.6, 3.2), Tint(0.478, 0.169, 0.235))
            p.sheet(p.hill(h * 0.85, h * 0.13, 1.3, 5.1), Tint(0.122, 0.361, 0.365))
        case .ink:
            let black = Tint(0.10, 0.10, 0.10)
            for k in 0..<13 {
                let x = 0.80 + 0.015 * CGFloat(k) + r.next() * 0.01, tall = h * (0.45 + 0.5 * r.next()), lean = -0.02 - 0.05 * r.next()
                let way = (0...10).map { j -> CGPoint in let t = CGFloat(j) / 10; return CGPoint(x: x + lean * t * t, y: h - tall * t) }
                p.shape(Painter.ribbon(way) { (t: CGFloat) -> CGFloat in 0.0030 * (1.05 - t) }, black, 0.35 + 0.55 * Double(r.next()))
            }
            // one small boat, and the water it is on
            let x: CGFloat = 0.60, y = h * 0.72
            p.shape(Painter.ribbon((0...12).map { j in let t = CGFloat(j) / 12; return CGPoint(x: x - 0.045 + 0.09 * t, y: y - pow(t * 2 - 1, 2) * 0.012) }) { (t: CGFloat) -> CGFloat in let u: CGFloat = t * 2 - 1; return 0.0065 * (1 - u * u * u * u) + 0.0006 }, black, 0.85)
            p.line([CGPoint(x: x + 0.005, y: y), CGPoint(x: x + 0.012, y: y - 0.042)], black, h: 0.0022, 0.85)
            p.shape([CGPoint(x: x + 0.012, y: y - 0.042), CGPoint(x: x + 0.040, y: y - 0.012), CGPoint(x: x + 0.008, y: y - 0.010)], black, 0.30)
            for (k, l) in [CGFloat(0.16), 0.24, 0.12].enumerated() { p.line([CGPoint(x: x - l / 2 + 0.02 * CGFloat(k), y: y + 0.014 + 0.008 * CGFloat(k)), CGPoint(x: x + l / 2, y: y + 0.0145 + 0.008 * CGFloat(k))], black, h: 0.0014, 0.35) }
        case .glow:
            let pale = Tint(0.75, 0.97, 1), blue = Tint(0.30, 0.62, 1)
            func wave(_ x: CGFloat) -> CGFloat { h * (0.60 + 0.22 * sin(x * 8 + 0.5) + 0.07 * sin(x * 21)) }
            for _ in 0..<420 {
                let x = r.next(), off = (r.next() + r.next() - 1), near = 1 - abs(off)
                p.dot(x, wave(x) + off * h * 0.34, 0.0008 + 0.0022 * r.next() * near, near > 0.7 ? pale : blue, 0.25 + 0.65 * Double(near))
            }
            for k in 0..<30 { let x = CGFloat(k) / 29; p.dot(x, wave(x), 0.028, blue, 0.045) }
        case .poster:
            let red = Tint(0.843, 0.286, 0.196), gold = Tint(0.925, 0.663, 0.180), teal = Tint(0.082, 0.463, 0.467), navy = Tint(0.106, 0.165, 0.267), sky = Tint(0.580, 0.780, 0.765), cream = Tint(0.980, 0.925, 0.816)
            for k in 0..<12 {
                let s = h, x = CGFloat(k) * s, back = [navy, sky, red, cream][k % 4], a = [gold, teal, cream, navy][k % 4]
                p.box(x, 0, s + 0.0005, s, back)
                switch k % 3 {
                case 0: p.shape([CGPoint(x: x, y: s), CGPoint(x: x + s / 2, y: s * 0.08), CGPoint(x: x + s, y: s)], a)
                case 1: p.shape((0...20).map { let t = CGFloat($0) / 20 * .pi; return CGPoint(x: x + s * (0.5 - 0.5 * cos(t)), y: s - s * 0.5 * sin(t)) }, a); p.dot(x + s / 2, s * 0.28, s * 0.11, a, 1)
                default: for j in 0..<3 { p.box(x + s * (0.10 + 0.30 * CGFloat(j)), s * 0.12, s * 0.17, s * 0.88, a) }
                }
            }
        case .pencil:
            for (n, t, tall) in [(260, Tint(0.45, 0.68, 0.26), CGFloat(0.55)), (200, Tint(0.20, 0.45, 0.22), 0.42)] {
                for _ in 0..<n { let x = r.next(), y = h * (1.02 - 0.14 * r.next()), l = h * tall * (0.5 + 0.7 * r.next()), a = (r.next() - 0.5) * 0.5; p.line([CGPoint(x: x, y: y), CGPoint(x: x + a * l, y: y - l)], t, h: 0.0036, 0.7) }
            }
            for (x, t) in [(CGFloat(0.12), Tint(0.86, 0.22, 0.36)), (0.47, Tint(0.96, 0.52, 0.18)), (0.80, Tint(0.55, 0.34, 0.76))] {
                let y = h * 0.34
                p.line([CGPoint(x: x, y: h * 0.95), CGPoint(x: x + 0.004, y: y)], Tint(0.20, 0.45, 0.22), h: 0.0042, 0.9)
                for k in 0..<18 { let a = CGFloat(k) * .pi / 9; p.line([CGPoint(x: x + 0.004 + cos(a) * 0.006, y: y + sin(a) * 0.006), CGPoint(x: x + 0.004 + cos(a) * 0.022, y: y + sin(a) * 0.022)], t, h: 0.0045, 0.85) }
                p.dot(x + 0.004, y, 0.007, Tint(0.97, 0.76, 0.20), 1)
            }
        case .minarets:  // a row of niches under the roof, and who sits on it
            let top = h * 0.48, line: CGFloat = 0.0024
            for (y, a) in [(top, 0.85), (top + h * 0.07, 0.6)] { p.line([CGPoint(x: -0.01, y: y), CGPoint(x: 1.01, y: y + 0.001)], words, h: line, a) }
            for k in 0..<13 {
                let x = (CGFloat(k) + 0.5) / 13
                p.line(Self.arch(CGPoint(x: x, y: h * 1.02), 0.026, h * 0.40), words, h: line * 0.9, 0.75)
                hatch(&p, CGPoint(x: x - 0.022, y: h * 0.78), CGPoint(x: x + 0.004, y: h * 0.72), CGPoint(x: x + 0.004, y: h), CGPoint(x: x - 0.022, y: h), 7, line * 0.55, 0.5)
            }
            for (x, s) in [(CGFloat(0.13), CGFloat(0.030)), (0.18, 0.025), (0.57, 0.030), (0.83, 0.027)] { bird(&p, CGPoint(x: x, y: top), s) }
        case .engraved:
            // a sprig either side of a lozenge
            let y = h * 0.42, tint = words
            p.shape(Self.diamond(0.5, y, 0.016), tint)
            p.shape(Self.diamond(0.5, y, 0.009), p.ground)
            for side: CGFloat in [-1, 1] {
                let way = (0...20).map { j -> CGPoint in let t = CGFloat(j) / 20; return CGPoint(x: 0.5 + side * (0.026 + 0.17 * t), y: y + 0.006 * sin(t * 6)) }
                p.shape(Painter.ribbon(way) { (t: CGFloat) -> CGFloat in 0.0016 * (1.1 - t) }, tint)
                for j in stride(from: 3, to: 20, by: 2) { for k: CGFloat in [-1, 1] { let a = way[j], l = 0.021 * (1.15 - CGFloat(j) / 24); p.shape(Painter.leaf(a, CGPoint(x: a.x + side * l, y: a.y + k * l * 0.72), 0.17), tint) } }
            }
        }
        return p.out
    }

    // MARK: How they are made

    /// From one place to another by hand: never quite straight.
    static func wander(_ a: CGPoint, _ b: CGPoint, _ off: CGFloat, _ r: inout Dice) -> [CGPoint] {
        let l = hypot(b.x - a.x, b.y - a.y), n = max(3, min(24, Int(l / 14))), nx = -(b.y - a.y) / max(l, 0.01), ny = (b.x - a.x) / max(l, 0.01)
        let one = r.next() * 6, two = r.next() * 6
        return (0...n).map { k in
            let t = CGFloat(k) / CGFloat(n), o = off * (sin(t * 5 + one) * 0.6 + sin(t * 13 + two) * 0.4)
            return CGPoint(x: a.x + (b.x - a.x) * t + nx * o, y: a.y + (b.y - a.y) * t + ny * o)
        }
    }
    /// A ring in one stroke of the brush, not quite closed.
    static func brushed(_ x: CGFloat, _ y: CGFloat, _ q: CGFloat, _ half: CGFloat, _ from: CGFloat) -> [CGPoint] {
        Painter.ribbon((0...40).map { k in let t = CGFloat(k) / 40, a = from + t * 5.75, o = q * (1 - 0.07 * t); return CGPoint(x: x + cos(a) * o, y: y + sin(a) * o) }) { (t: CGFloat) -> CGFloat in let k: CGFloat = t < 0.1 ? 0.6 + t * 5 : 1.15 - t * 0.9; return half * k }
    }
    static func ring(_ x: CGFloat, _ y: CGFloat, _ q: CGFloat) -> [CGPoint] { shut(Painter.circle(x, y, q)) }
    static func shut(_ p: [CGPoint]) -> [CGPoint] { p + [p[0]] }
    static func diamond(_ x: CGFloat, _ y: CGFloat, _ q: CGFloat) -> [CGPoint] { [CGPoint(x: x - q, y: y), CGPoint(x: x, y: y - q), CGPoint(x: x + q, y: y), CGPoint(x: x, y: y + q)] }
    static func square(_ x: CGFloat, _ y: CGFloat, _ q: CGFloat) -> [CGPoint] { [CGPoint(x: x - q, y: y - q), CGPoint(x: x + q, y: y - q), CGPoint(x: x + q, y: y + q), CGPoint(x: x - q, y: y + q)] }
    static func rounded(_ w: CGFloat, _ h: CGFloat, _ q: CGFloat, _ c: CGFloat) -> [CGPoint] {
        let all: [(CGFloat, CGFloat, CGFloat)] = [(w - q - c, h - q - c, 0), (q + c, h - q - c, 1), (q + c, q + c, 2), (w - q - c, q + c, 3)]
        return all.flatMap { x, y, k in (0...8).map { (j: Int) -> CGPoint in let a: CGFloat = (k + CGFloat(j) / 8) * .pi / 2; return CGPoint(x: x + cos(a) * c, y: y + sin(a) * c) } }
    }
}
