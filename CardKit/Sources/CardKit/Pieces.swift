import Foundation

/// Something lifted off a card, its surroundings see-through.
public struct Piece: Sendable {
    public enum Kind: String, Sendable, Codable {
        /// A line of pen lettering, or a line drawing.
        case ink
        /// Matching things in a line: gems, dots, a printed strip.
        case row
        /// A shape cut out: a sticker, a painted figure.
        case sticker
        /// A swatch of tape, patterned paper or flat paint that repeats without a seam.
        case texture
    }
    public var kind: Kind
    public var image: Pixels
    /// Where it was on the card, as shares of its width and height.
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double
    /// How it was turned on the card, in radians; the picture itself lies flat.
    public var angle = 0.0
}

public struct Pieces: Sendable {
    public var all: [Piece]
    public var colours: [Tint]
    public func of(_ kind: Piece.Kind) -> [Piece] { all.filter { $0.kind == kind } }
}

private struct Row { var parts: [Part]; var a: Point; var b: Point; var wide: Double; var filled: Bool }

/* Takes a cleaned card (white paper, Look.clean) apart.
   1. whatever is not paper is either thick (tape, gems, stickers, paint) or thin (pen);
   2. thick things that match and sit in a line are a row, cut out along the line it makes;
   3. the other thick things are cut out as stickers, and give a swatch when they are the same all over;
   4. the rest is lettering and line drawing, gathered into lines. */
public enum Lift {
    public static func pieces(_ given: Pixels) -> Pieces {
        let card = Scan.unruled(given)
        let w = card.width, h = card.height, n = w * h, u = Double(max(w, h)) / 1800  // sizes below are at 1800 across
        let marks = Mask(strength(card)) { $0 > 0.17 }, colours = Scan.colours(card, max: 5)
        let shut = marks.grown(whole(2 * u)).shrunk(whole(2 * u)), depth = shut.depth()
        let solid = thick(shut, depth, u)
        // painted edge to edge: it is one picture, and stays whole
        if solid.contains(where: { $0.px.count > n * 7 / 10 }) { return Pieces(all: [], colours: colours) }

        let rows = findRows(solid, card, marks, u)
        var taken = Mask(w, h), used = Set<Int>()
        for r in rows {
            for p in r.parts { used.insert(p.px[0]); for i in p.px { taken.on[i] = true } }
            if r.filled { cover(&taken, r) }
        }
        var out = rows.map { cutRow(card, $0) }, gone = taken
        // no thicker than a marker makes: that is ink; mostly under a row: a scrap of it
        var paint = Mask(w, h)
        for p in solid where !used.contains(p.px[0]) && 2 * Double(p.px.map({ depth[$0] }).max()!) >= 46 * u {
            let free = p.px.filter { !taken.on[$0] }
            if free.count * 2 > p.px.count { for i in free { paint.on[i] = true } }
        }
        // pale spots in the paint are part of it, and so is a wash they broke into pieces
        let r = whole(13 * u)
        for p in paint.grown(r).shrunk(r).minus(taken).parts(least: whole(1500 * u * u)) {
            var m = Mask(w, h)
            for i in p.px { m.on[i] = true }
            m = m.plugged(p.box).minus(taken)
            var free = 0
            for i in m.on.indices where m.on[i] { gone.on[i] = true; free += 1 }
            let sw = swatch(card, m, p.box, u)
            if let sw { out.append(sw) }
            let full = p.filled(w), edge = p.box.x0 < 3 || p.box.y0 < 3 || p.box.x1 > w - 3 || p.box.y1 > h - 3
            let whole = Double(free) / Double(full.count)
            if sw == nil || (!edge && whole > 0.8) {
                if whole > 0.955 { for i in full { m.on[i] = true } }
                out.append(cutShape(card, m, p.box))
            }
        }
        out += lettering(card, marks.minus(gone.grown(CardKit.whole(4 * u))), gone.grown(CardKit.whole(7 * u)), u)
        return Pieces(all: out, colours: colours)
    }

    /// How far each point is from white paper, by darkness or by colour.
    static func strength(_ card: Pixels) -> Plane {
        Plane((0..<card.width * card.height).map { i in
            let r = Float(card.data[i * 4]) / 255, g = Float(card.data[i * 4 + 1]) / 255, b = Float(card.data[i * 4 + 2]) / 255
            return max(1 - luma(r, g, b), (max(r, g, b) - min(r, g, b)) * 1.1)
        }, card.width, card.height)
    }

    /// The thick things, each grown back out from its own middle so that two that only touch stay two.
    private static func thick(_ shut: Mask, _ depth: [Float], _ u: Double) -> [Part] {
        let w = shut.w, h = shut.h
        // beads laid close touch each other: gone in deeper, one core comes apart into several as deep as each other
        var cores: [(px: [Int], out: Int)] = []
        for p in Mask(Plane(depth, w, h), { $0 > Float(10 * u) }).parts(least: whole(30 * u * u)) {
            let most = p.px.map { depth[$0] }.max()!, level = most * 0.6
            if Double(most) < 60 * u, Double(level) > 10 * u {
                var m = Mask(w, h)
                for i in p.px where depth[i] > level { m.on[i] = true }
                let q = m.parts(least: 9).filter { $0.px.map { depth[$0] }.max()! > most * 0.75 }
                if q.count > 1 { cores += q.map { ($0.px, whole(level) + 1) }; continue }
            }
            cores.append((p.px, whole(11 * u)))
        }
        var owner = [Int32](repeating: -1, count: w * h), px = cores.map(\.px), front: [Int] = []
        for (k, c) in cores.enumerated() { for i in c.px { owner[i] = Int32(k); front.append(i) } }
        for round in 0..<(cores.map(\.out).max() ?? 0) {
            var next: [Int] = []
            for i in front where round < cores[Int(owner[i])].out {
                let x = i % w, l = x > 0, r = x < w - 1
                // corners count every other round, which keeps round things round
                var by = [l ? i - 1 : -1, r ? i + 1 : -1, i - w, i + w]
                if round % 2 == 1 { by += [l ? i - w - 1 : -1, r ? i - w + 1 : -1, l ? i + w - 1 : -1, r ? i + w + 1 : -1] }
                for j in by where j >= 0 && j < w * h && owner[j] < 0 && shut.on[j] {
                    owner[j] = owner[i]
                    px[Int(owner[i])].append(j)
                    next.append(j)
                }
            }
            front = next
        }
        // a pen line that touches grew a stub; a stub has little of the thing around it
        let r = whole(6 * u)
        var own = [Bool](repeating: false, count: w * h)
        return px.filter { $0.count > whole(260 * u * u) }.map { px in
            for i in px { own[i] = true }
            let trimmed = px.filter { i in
                let x = i % w, y = i / w
                var on = 0, of = 0
                for v in max(0, y - r)...min(h - 1, y + r) { for q in max(0, x - r)...min(w - 1, x + r) { of += 1; if own[v * w + q] { on += 1 } } }
                return on * 3 > of
            }
            for i in px { own[i] = false }
            return Part(trimmed, w)
        }.sorted { $0.px.count > $1.px.count }
    }

    // MARK: Rows

    private static func colour(_ p: Part, _ card: Pixels) -> SIMD3<Float> {
        var s = SIMD3<Float>.zero
        for i in p.px { s += SIMD3(Float(card.data[i * 4]), Float(card.data[i * 4 + 1]), Float(card.data[i * 4 + 2])) }
        return s / Float(p.px.count * 255)
    }

    /// At least five alike, evenly spaced along a line that may bow a little.
    private static func findRows(_ solid: [Part], _ card: Pixels, _ marks: Mask, _ u: Double) -> [Row] {
        var left = solid.filter { $0.size < 260 * u }, out: [Row] = []
        func alike(_ a: Part, _ b: Part) -> Bool {
            let r = Double(a.px.count) / Double(b.px.count), d = colour(a, card) - colour(b, card)
            func near(_ p: Int, _ q: Int) -> Bool { Double(min(p, q)) > Double(max(p, q)) * 0.68 }
            return r > 0.66 && r < 1.5 && near(a.box.w, b.box.w) && near(a.box.h, b.box.h) && (d * d).sum().squareRoot() < 0.3
        }
        while true {
            var best: [Part] = []
            for a in left {
                let kin = left.filter { alike(a, $0) }
                for b in kin where b.px[0] != a.px[0] {
                    let gap = hypot(b.cx - a.cx, b.cy - a.cy), dx = (b.cx - a.cx) / gap, dy = (b.cy - a.cy) / gap
                    if gap > a.size * 3 { continue }
                    var run = [a, b], at = b, step = gap
                    // walk on from one to the next, allowing for a few hidden under something else
                    while true {
                        let next = kin.compactMap { p -> (Part, Double, Double)? in
                            let vx = p.cx - at.cx, vy = p.cy - at.cy, on = vx * dx + vy * dy, off = abs(vx * dy - vy * dx), hops = (on / step).rounded()
                            guard on > step * 0.6, hops <= 6, abs(on / step - hops) < 0.12 + 0.1 * hops, off < a.size * 0.2 * hops + 2 else { return nil }
                            return (p, on, hops)
                        }.min { $0.1 < $1.1 }
                        guard let next else { break }
                        step = step * 0.7 + next.1 / next.2 * 0.3
                        run.append(next.0)
                        at = next.0
                    }
                    if run.count > best.count { best = run }
                }
            }
            if best.count < 5 { return out }
            // much the same shape too, one laid over the next: letters are not, gems and printed blocks are
            let same = zip(best, best.dropFirst()).map { overlap($0, $1, marks.w) }.sorted()
            if same[same.count / 2] < 0.62 {
                left.removeAll { $0.px[0] == best[0].px[0] }
                continue
            }
            let ids = Set(best.map { $0.px[0] })
            left.removeAll { ids.contains($0.px[0]) }
            let r = row(best, marks)
            if r.filled {  // what is printed between them belongs to the strip
                var m = Mask(marks.w, marks.h)
                cover(&m, r)
                left.removeAll { m.on[Int($0.cy) * m.w + Int($0.cx)] }
            }
            out.append(r)
        }
    }

    /// The share of two shapes that coincides once their middles do.
    private static func overlap(_ a: Part, _ b: Part, _ w: Int) -> Double {
        let dx = whole(b.cx - a.cx), dy = whole(b.cy - a.cy), B = Set(b.px)
        let both = a.px.reduce(0) { $0 + (B.contains($1 + dy * w + dx) ? 1 : 0) }
        return Double(both) / Double(a.px.count + b.px.count - both)
    }

    private static func row(_ run: [Part], _ marks: Mask) -> Row {
        // one that could not be told apart (a glare, a pen line across it) is taken to be the shape of its neighbour
        var whole: [Part] = [run[0]]
        let pitch = step(run)
        for q in run.dropFirst() {
            let p = whole[whole.count - 1], hops = max(1, Int((hypot(q.cx - p.cx, q.cy - p.cy) / pitch).rounded()))
            for k in 1..<max(2, hops) where hops > 1 {
                let dx = Int((q.cx - p.cx) * Double(k) / Double(hops)), dy = Int((q.cy - p.cy) * Double(k) / Double(hops)), px = p.px.map { $0 + dy * marks.w + dx }
                if px.filter({ marks.on[$0] }).count * 2 > px.count { whole.append(Part(px, marks.w)) }
            }
            whole.append(q)
        }
        let run = whole
        let a = run[0], b = run[run.count - 1], L = hypot(b.cx - a.cx, b.cy - a.cy), dx = (b.cx - a.cx) / L, dy = (b.cy - a.cy) / L
        // each one's reach along and across the row (all but its last hundredth, which is often a stray speck)
        var along: [Double] = [], across: [Double] = []
        for p in run {
            func reach(_ ax: Double, _ ay: Double) -> Double {
                let s = p.px.map { abs((Double($0 % marks.w) - p.cx) * ax + (Double($0 / marks.w) - p.cy) * ay) }.sorted()
                return s[Int(Double(s.count - 1) * 0.985)]
            }
            along.append(reach(dx, dy))
            across.append(reach(-dy, dx))
        }
        let half = along.sorted()[along.count / 2], wide = across.sorted()[across.count / 2]
        // anything drawn between two of them makes it a printed strip rather than separate things
        var drawn = 0, looked = 0
        for (p, q) in zip(run, run.dropFirst()) {
            let g = hypot(q.cx - p.cx, q.cy - p.cy)
            for s in stride(from: half * 1.25, to: g - half * 1.25, by: 1) {
                for o in stride(from: -wide * 0.7, through: wide * 0.7, by: 2) {
                    let x = Int(p.cx + (q.cx - p.cx) * s / g - dy * o), y = Int(p.cy + (q.cy - p.cy) * s / g + dx * o)
                    if x < 0 || y < 0 || x >= marks.w || y >= marks.h { continue }
                    looked += 1
                    if marks.on[y * marks.w + x] { drawn += 1 }
                }
            }
        }
        let e = half
        return Row(parts: run, a: Point(a.cx - dx * e, a.cy - dy * e), b: Point(b.cx + dx * e, b.cy + dy * e), wide: wide, filled: step(run) > half * 2.6 && looked > 50 && Double(drawn) > Double(looked) * 0.08)
    }

    private static func step(_ run: [Part]) -> Double {
        zip(run, run.dropFirst()).map { hypot($1.cx - $0.cx, $1.cy - $0.cy) }.sorted()[(run.count - 1) / 2]
    }

    private static func cover(_ m: inout Mask, _ r: Row) {
        let L = hypot(r.b.x - r.a.x, r.b.y - r.a.y), dx = (r.b.x - r.a.x) / L, dy = (r.b.y - r.a.y) / L
        for y in 0..<m.h {
            for x in 0..<m.w {
                let vx = Double(x) - r.a.x, vy = Double(y) - r.a.y, on = vx * dx + vy * dy, off = abs(vx * dy - vy * dx)
                // on past the ends too: a strip usually runs off the card
                if on > -r.wide * 3, on < L + r.wide * 3, off < r.wide * 1.15 { m.on[y * m.w + x] = true }
            }
        }
    }

    /// The row turned to lie flat, left to right.
    private static func cutRow(_ card: Pixels, _ r: Row) -> Piece {
        var a = r.a, b = r.b
        if b.x < a.x { swap(&a, &b) }
        let L = hypot(b.x - a.x, b.y - a.y), dx = (b.x - a.x) / L, dy = (b.y - a.y) / L
        // the row may bow: allow for its members' own offsets
        let bow = r.filled ? 0 : r.parts.map { abs(($0.cx - a.x) * dy - ($0.cy - a.y) * dx) }.max()!
        let half = r.wide * (r.filled ? 0.9 : 1.06) + bow, W = Int(L), H = max(2, Int(half * 2))
        var keep = Plane(card.width, card.height)
        if !r.filled {
            for p in r.parts { for i in p.filled(card.width) { keep.v[i] = 1 } }
            keep = box(keep, 1)
        }
        var out = Pixels(width: W, height: H)
        for y in 0..<H {
            for x in 0..<W {
                let s = Double(x) + 0.5, o = Double(y) + 0.5 - half, X = a.x + dx * s - dy * o, Y = a.y + dy * s + dx * o
                let c = sample(card, X, Y), k = (y * W + x) * 4
                for j in 0..<3 { out.data[k + j] = byte(c[j]) }
                let xi = clamp(Int(X), 0, card.width - 1), yi = clamp(Int(Y), 0, card.height - 1)
                out.data[k + 3] = r.filled ? 255 : byte(smooth(0.35, 0.95, keep.v[yi * card.width + xi]))
            }
        }
        let bx = r.parts.dropFirst().reduce(r.parts[0].box) { $0.with($1.box) }
        var piece = placed(.row, out, bx, card)
        piece.angle = atan2(dy, dx)
        return piece
    }

    @inline(__always) static func sample(_ p: Pixels, _ X: Double, _ Y: Double) -> SIMD4<Float> {
        let x = clamp(X - 0.5, 0, Double(p.width) - 1.001), y = clamp(Y - 0.5, 0, Double(p.height) - 1.001), xi = Int(x), yi = Int(y), fx = Float(x - Double(xi)), fy = Float(y - Double(yi))
        let i = (yi * p.width + xi) * 4, j = i + p.width * 4
        @inline(__always) func at(_ i: Int) -> SIMD4<Float> { SIMD4(Float(p.data[i]), Float(p.data[i + 1]), Float(p.data[i + 2]), Float(p.data[i + 3])) / 255 }
        return (at(i) * (1 - fx) + at(i + 4) * fx) * (1 - fy) + (at(j) * (1 - fx) + at(j + 4) * fx) * fy
    }

    private static func placed(_ kind: Piece.Kind, _ image: Pixels, _ b: Box, _ card: Pixels) -> Piece {
        let W = Double(card.width), H = Double(card.height)
        return Piece(kind: kind, image: image, x: Double(b.x0) / W, y: Double(b.y0) / H, width: Double(b.w) / W, height: Double(b.h) / H)
    }

    // MARK: Shapes and swatches

    private static func cutShape(_ card: Pixels, _ m: Mask, _ b: Box) -> Piece {
        let soft = box(Plane(m.on.map { $0 ? 1 : 0 }, m.w, m.h), 1)
        var out = Pixels(width: b.w, height: b.h)
        for y in 0..<b.h {
            for x in 0..<b.w {
                let i = (y + b.y0) * m.w + x + b.x0, k = (y * b.w + x) * 4
                for j in 0..<3 { out.data[k + j] = card.data[i * 4 + j] }
                out.data[k + 3] = byte(smooth(0.4, 1, soft.v[i]))
            }
        }
        return placed(.sticker, out, b, card)
    }

    /// The largest upright rectangle inside a mask, looked for on a grid of small squares.
    private static func rectangle(_ m: Mask, _ b: Box, _ g: Int) -> Box? {
        let W = b.w / g, H = b.h / g
        if W < 3 || H < 3 { return nil }
        var up = [Int](repeating: 0, count: W), best = 0, out: Box?
        for y in 0..<H {
            for x in 0..<W {
                var full = true
                for v in 0..<g where full { for u in 0..<g where !m.on[(b.y0 + y * g + v) * m.w + b.x0 + x * g + u] { full = false; break } }
                up[x] = full ? up[x] + 1 : 0
            }
            for x in 0..<W where up[x] > 0 {
                var low = up[x]
                for u in x..<W {
                    low = min(low, up[u])
                    if low == 0 { break }
                    // a longer swatch shows more of the pattern, so a sliver doesn't win on area
                    let area = low * (u - x + 1)
                    if area > best, low >= 3 { best = area; out = Box(x0: b.x0 + x * g, y0: b.y0 + (y - low + 1) * g, x1: b.x0 + (u + 1) * g, y1: b.y0 + (y + 1) * g) }
                }
            }
        }
        return out
    }

    /// A repeating swatch, if the shape is big and looks the same all over.
    private static func swatch(_ card: Pixels, _ m: Mask, _ b: Box, _ u: Double) -> Piece? {
        let area = Double(m.on.lazy.filter { $0 }.count)
        guard area > 24000 * u * u else { return nil }
        // small holes are the pattern's own pale spots
        var whole = m.grown(CardKit.whole(5 * u)).shrunk(CardKit.whole(5 * u))
        // and anything much darker than the rest is written on top of it
        let lum = Plane((0..<m.on.count).map { luma(Float(card.data[$0 * 4]), Float(card.data[$0 * 4 + 1]), Float(card.data[$0 * 4 + 2])) }, m.w, m.h)
        let usual = m.on.indices.filter { m.on[$0] }.map { lum.v[$0] }.sorted()
        let dark = Mask(lum) { $0 < usual[usual.count / 2] * 0.45 }
        whole = whole.minus(dark.grown(CardKit.whole(4 * u)))
        guard let r = rectangle(whole, b, max(4, CardKit.whole(8 * u))), Double(r.w * r.h) > max(area * 0.14, 14000 * u * u) else { return nil }
        let e = CardKit.whole(5 * u), x0 = r.x0 + e, y0 = r.y0 + e, W = r.w - 2 * e, H = r.h - 2 * e
        let P = (0..<3).map { j in Plane((0..<W * H).map { Float(card.data[((y0 + $0 / W) * card.width + x0 + $0 % W) * 4 + j]) / 255 }, W, H) }
        let wide = max(8, min(W, H) / 3), low = P.map { box(box($0, wide), wide) }
        var mean = [Float](repeating: 0, count: 3), sway: Float = 0
        for j in 0..<3 {
            mean[j] = P[j].v.reduce(0, +) / Float(W * H)
            sway = max(sway, (low[j].v.reduce(0) { $0 + ($1 - mean[j]) * ($1 - mean[j]) } / Float(W * H)).squareRoot())
        }
        if sway > 0.075 { return nil }  // it changes from end to end: a picture, not a pattern
        var flat = Pixels(width: W, height: H)
        for i in 0..<(W * H) {
            for j in 0..<3 { flat.data[i * 4 + j] = byte(P[j].v[i] * mean[j] / max(0.02, low[j].v[i])) }
            flat.data[i * 4 + 3] = 255
        }
        return placed(.texture, seamless(flat), Box(x0: x0, y0: y0, x1: x0 + W, y1: y0 + H), card)
    }

    /* Repeats sideways without a seam: the end is faded into the start at the length where the two match
       best, which for a printed pattern is a whole number of repeats. Up and down it is mirrored when drawn. */
    private static func seamless(_ p: Pixels) -> Pixels {
        let W = p.width, H = p.height, fade = max(8, min(W / 6, 60))
        var best = Float.infinity, cut = W - fade
        for c in max(fade * 2, W / 2)...max(fade * 2, W - fade) {
            var d: Float = 0
            for y in stride(from: 0, to: H, by: 5) {
                for x in stride(from: 0, to: fade, by: 3) {
                    for j in 0..<3 { d += abs(Float(p.data[(y * W + x) * 4 + j]) - Float(p.data[(y * W + min(W - 1, c + x)) * 4 + j])) }
                }
            }
            if d < best * 0.995 { best = d; cut = c }
        }
        var out = Pixels(width: cut, height: H)
        for y in 0..<H {
            for x in 0..<cut {
                let t = min(1, Float(x) / Float(fade))
                for j in 0..<3 {
                    let a = Float(p.data[(y * W + x) * 4 + j]), b = Float(p.data[(y * W + min(W - 1, cut + x)) * 4 + j])
                    out.data[(y * cut + x) * 4 + j] = UInt8(a * t + b * (1 - t))
                }
                out.data[(y * cut + x) * 4 + 3] = 255
            }
        }
        return out
    }

    // MARK: Lettering

    private static func lettering(_ card: Pixels, _ thin: Mask, _ beside: Mask, _ u: Double) -> [Piece] {
        // a scrap left along something that was cut out is its edge, not a pen stroke
        var strokes = thin.parts(least: whole(10 * u * u)).filter { p in p.size > 40 * u || !p.px.contains { beside.on[$0] } }
        // a dot belongs to the letter it is beside, and a small letter to the word it is in; a speck with nothing near it is dirt
        var near = strokes.filter { $0.size > 26 * u }, small = strokes.filter { $0.size <= 26 * u && $0.px.count > whole(24 * u * u) }
        strokes = near
        while !near.isEmpty {
            let found = small.filter { s in near.contains { $0.box.gap(s.box) < 22 * u } }, ids = Set(found.map { $0.px[0] })
            strokes += found
            small.removeAll { ids.contains($0.px[0]) }
            // only letters carry on a word; a dot doesn't lead to the next dot
            near = found.filter { $0.size > 15 * u }
        }
        var lines: [(box: Box, parts: [Part])] = []
        for s in strokes.sorted(by: { $0.size > $1.size }) {
            // the line whose height it shares most
            func shared(_ b: Box) -> Double { Double(min(b.y1, s.box.y1) - max(b.y0, s.box.y0)) / Double(max(1, min(b.h, s.box.h))) }
            if let i = lines.indices.max(by: { shared(lines[$0].box) < shared(lines[$1].box) }), shared(lines[i].box) > 0.45 || (s.size < 40 * u && lines[i].box.gap(s.box) < 20 * u) {
                lines[i].box = lines[i].box.with(s.box)
                lines[i].parts.append(s)
            } else { lines.append((s.box, [s])) }
        }
        // a wide gap is two things side by side, not two words
        let split = lines.flatMap { line -> [(box: Box, parts: [Part])] in
            var out: [(box: Box, parts: [Part])] = []
            for p in line.parts.sorted(by: { $0.box.x0 < $1.box.x0 }) {
                if let l = out.last, p.box.x0 - l.box.x1 < line.box.h * 7 / 5 { out[out.count - 1] = (l.box.with(p.box), l.parts + [p]) } else { out.append((p.box, [p])) }
            }
            return out.map { trimmed($0) }
        }
        return split.filter { $0.parts.reduce(0) { $0 + $1.px.count } > whole(300 * u * u) && $0.box.w > whole(60 * u) }
            .sorted { $0.box.y0 < $1.box.y0 }
            .map { cutInk(card, $0.parts, $0.box, u) }
    }

    /// A line without a small stroke standing off by itself at either end: that is a drawing's, not a letter.
    private static func trimmed(_ line: (box: Box, parts: [Part])) -> (box: Box, parts: [Part]) {
        var parts = line.parts.sorted { $0.box.x0 < $1.box.x0 }
        func box(_ p: [Part]) -> Box { p.dropFirst().reduce(p[0].box) { $0.with($1.box) } }
        func stray(_ p: Part, _ rest: [Part]) -> Bool {
            let b = box(rest), gap = max(b.x0 - p.box.x1, p.box.x0 - b.x1)
            return p.box.h * 5 < b.h * 2 && p.box.w * 5 < b.h * 2 && gap * 20 > b.h * 9
        }
        while parts.count > 3, stray(parts[parts.count - 1], Array(parts.dropLast())) { parts.removeLast() }
        while parts.count > 3, stray(parts[0], Array(parts.dropFirst())) { parts.removeFirst() }
        return (box(parts), parts)
    }

    /// Pen lifted off the white paper: what is left is the ink's own colour, as see-through as it was pale.
    private static func cutInk(_ card: Pixels, _ parts: [Part], _ b0: Box, _ u: Double) -> Piece {
        let e = whole(3 * u), b = Box(x0: max(0, b0.x0 - e), y0: max(0, b0.y0 - e), x1: min(card.width, b0.x1 + e), y1: min(card.height, b0.y1 + e))
        var near = Mask(card.width, card.height)
        for p in parts { for i in p.px { near.on[i] = true } }
        near = near.grown(max(1, whole(2 * u)))
        // how dark this pen gets
        let full = parts.flatMap(\.px).map { i in min(card.data[i * 4], card.data[i * 4 + 1], card.data[i * 4 + 2]) }.sorted()
        let deep = 1 - Float(full[full.count / 5]) / 255
        var out = Pixels(width: b.w, height: b.h)
        for y in 0..<b.h {
            for x in 0..<b.w {
                let i = (y + b.y0) * card.width + x + b.x0, k = (y * b.w + x) * 4
                if !near.on[i] { continue }
                let c = (0..<3).map { Float(card.data[i * 4 + $0]) / 255 }, a = clamp((1 - c.min()!) / max(0.2, deep), 0, 1)
                if a < 0.04 { continue }
                for j in 0..<3 { out.data[k + j] = byte((c[j] - (1 - a)) / a) }
                out.data[k + 3] = byte(a)
            }
        }
        return placed(.ink, out, b, card)
    }
}
