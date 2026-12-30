import Foundation

/* For paintings and anything that shines, one photo can't say what is paint and what is light. Two simple things can:
   - the same card from a few places: shine moves, paint doesn't;
   - a blank white sheet in the card's place: whatever isn't white on it is the light. */
extension Scan {
    /// Takes the shine off: every shot is a straightened picture of the same card, all of one size. The first is the one kept to.
    public static func withoutShine(_ shots: [Pixels]) -> Pixels {
        guard let first = shots.first, shots.count > 1 else { return shots.first ?? Pixels(width: 1, height: 1) }
        let W = first.width, H = first.height, n = W * H
        let others = shots.dropFirst().filter { $0.width == W && $0.height == H }.map { matched(aligned($0, to: first), to: first) }
        var out = first
        let all = [first] + others
        // how much brighter the first is than the rest agree on, softened so no edge shows where shine was replaced
        var extra = Plane(W, H), best = [UInt8](repeating: 0, count: n)
        for k in 0..<n {
            func l(_ p: Pixels) -> Float { luma(Float(p.data[k * 4]), Float(p.data[k * 4 + 1]), Float(p.data[k * 4 + 2])) / 255 }
            var low = Float(9), at = 0
            for (i, p) in all.enumerated() { let v = l(p); if v < low { low = v; at = i } }
            extra.v[k] = l(first) - low
            best[k] = UInt8(at)
        }
        // the change must cover some ground: a pixel here and there is an edge that didn't quite line up
        let r = max(2, max(W, H) / 450), soft = box(box(extra, r), r)
        // and it reaches past the bright middle of the shine to its soft rim
        let wide = box(soft.map { smooth(0.018, 0.05, $0) }, r * 4)
        for k in 0..<n where wide.v[k] > 0 {
            let t = min(1, wide.v[k] * 2)
            var mix = SIMD3<Float>(repeating: 0), weight = Float(0)
            // of the other shots, those not shining here themselves
            let darkest = all[Int(best[k])], ld = luma(Float(darkest.data[k * 4]), Float(darkest.data[k * 4 + 1]), Float(darkest.data[k * 4 + 2]))
            for p in all {
                let c = SIMD3(Float(p.data[k * 4]), Float(p.data[k * 4 + 1]), Float(p.data[k * 4 + 2])), g = expf(-max(0, luma(c.x, c.y, c.z) - ld) / 6)
                mix += c * g
                weight += g
            }
            mix /= weight
            for j in 0..<3 { out.data[k * 4 + j] = UInt8(clamp(Float(first.data[k * 4 + j]) * (1 - t) + mix[j] * t + 0.5, 0, 255)) }
        }
        return out
    }

    /// Evens the light with a blank sheet seen in the card's place, straightened as the card was. Colours come out as they are on white paper.
    public static func evened(_ card: Pixels, by blank: Pixels) -> Pixels {
        let w = 96, h = max(8, w * card.height / card.width), W = card.width, H = card.height
        // the light is smooth, so the sheet's own marks and creases go
        let light = shrink(blank, w, h).map { p in box(box(box(p, 4), 4), 4).map { max($0, 0.04) } }
        var out = card
        for y in 0..<H {
            let v = clamp((Float(y) + 0.5) * Float(h) / Float(H) - 0.5, 0, Float(h) - 1.001), yi = Int(v), fy = v - Float(yi)
            for x in 0..<W {
                let u = clamp((Float(x) + 0.5) * Float(w) / Float(W) - 0.5, 0, Float(w) - 1.001), xi = Int(u), fx = u - Float(xi), i = yi * w + xi, k = (y * W + x) * 4
                for j in 0..<3 {
                    let b = light[j].v, l = (b[i] * (1 - fx) + b[i + 1] * fx) * (1 - fy) + (b[i + w] * (1 - fx) + b[i + w + 1] * fx) * fy
                    // photos hold light bent by sRGB's curve; it divides straight only after unbending
                    out.data[k + j] = byte(bent(min(1, straight(Float(card.data[k + j]) / 255) / straight(l) * 0.94)))
                }
            }
        }
        return out
    }

    private static func straight(_ v: Float) -> Float { v <= 0.04045 ? v / 12.92 : powf((v + 0.055) / 1.055, 2.4) }
    private static func bent(_ v: Float) -> Float { v <= 0.0031308 ? v * 12.92 : 1.055 * powf(v, 1 / 2.4) - 0.055 }

    /// Moves a shot onto another: small tiles are matched, and the moves between them eased, so a lens's bend and raised gems follow too.
    static func aligned(_ shot: Pixels, to first: Pixels) -> Pixels {
        let W = first.width, H = first.height
        var gx: [[Float]] = [], gy: [[Float]] = []
        let nx = 14, ny = max(3, nx * H / W)
        // coarse, then fine: each pass starts from the last one's moves
        for (small, reach, half) in [(450, 9, 16), (1350, 5, 22)] {
            let k = Double(min(small, max(W, H))) / Double(max(W, H)), w = Int(Double(W) * k), h = Int(Double(H) * k)
            let a = edges(first, w, h), b = edges(shot, w, h)
            var mx = [[Float]](repeating: [Float](repeating: .nan, count: nx), count: ny), my = mx
            for r in 0..<ny {
                for c in 0..<nx {
                    let x = Int((Double(c) + 0.5) / Double(nx) * Double(w)), y = Int((Double(r) + 0.5) / Double(ny) * Double(h))
                    let sx = gx.isEmpty ? 0 : Int((Double(gx[r][c]) * k).rounded()), sy = gy.isEmpty ? 0 : Int((Double(gy[r][c]) * k).rounded())
                    var scores = [Float](repeating: -1, count: (2 * reach + 1) * (2 * reach + 1)), top = Float(-1), at = (0, 0)
                    for dy in -reach...reach {
                        for dx in -reach...reach {
                            let s = likeness(a, b, x, y, sx + dx, sy + dy, half)
                            scores[(dy + reach) * (2 * reach + 1) + dx + reach] = s
                            if s > top { top = s; at = (dx, dy) }
                        }
                    }
                    guard top > 0.45, abs(at.0) < reach, abs(at.1) < reach else { continue }
                    func s(_ dx: Int, _ dy: Int) -> Float { scores[(dy + reach) * (2 * reach + 1) + dx + reach] }
                    func peak(_ l: Float, _ m: Float, _ r: Float) -> Float { let d = l - 2 * m + r; return abs(d) < 1e-6 ? 0 : clamp((l - r) / (2 * d), -0.5, 0.5) }
                    mx[r][c] = (Float(sx + at.0) + peak(s(at.0 - 1, at.1), top, s(at.0 + 1, at.1))) / Float(k)
                    my[r][c] = (Float(sy + at.1) + peak(s(at.0, at.1 - 1), top, s(at.0, at.1 + 1))) / Float(k)
                }
            }
            gx = eased(mx, gx)
            gy = eased(my, gy)
        }
        var out = Pixels(width: W, height: H)
        for y in 0..<H {
            let v = clamp((Double(y) + 0.5) / Double(H) * Double(ny) - 0.5, 0, Double(ny) - 1.001), r = Int(v), fr = Float(v - Double(r))
            for x in 0..<W {
                let u = clamp((Double(x) + 0.5) / Double(W) * Double(nx) - 0.5, 0, Double(nx) - 1.001), c = Int(u), fc = Float(u - Double(c))
                func at(_ g: [[Float]]) -> Float { (g[r][c] * (1 - fc) + g[r][c + 1] * fc) * (1 - fr) + (g[r + 1][c] * (1 - fc) + g[r + 1][c + 1] * fc) * fr }
                let X = clamp(Float(x) + at(gx), 0, Float(W) - 1.001), Y = clamp(Float(y) + at(gy), 0, Float(H) - 1.001), xi = Int(X), yi = Int(Y), fx = X - Float(xi), fy = Y - Float(yi)
                let i = (yi * W + xi) * 4, o = (y * W + x) * 4
                for j in 0..<3 {
                    let t = (Float(shot.data[i + j]) * (1 - fx) + Float(shot.data[i + 4 + j]) * fx) * (1 - fy) + (Float(shot.data[i + W * 4 + j]) * (1 - fx) + Float(shot.data[i + W * 4 + 4 + j]) * fx) * fy
                    out.data[o + j] = UInt8(t + 0.5)
                }
                out.data[o + 3] = 255
            }
        }
        return out
    }

    /// Light and dark against what is around, which shine and shadow change little.
    private static func edges(_ p: Pixels, _ w: Int, _ h: Int) -> Plane {
        let s = shrink(p, w, h), l = Plane((0..<w * h).map { luma(s[0].v[$0], s[1].v[$0], s[2].v[$0]) }, w, h), m = box(l, 5)
        return Plane((0..<w * h).map { l.v[$0] - m.v[$0] }, w, h)
    }

    private static func likeness(_ a: Plane, _ b: Plane, _ x: Int, _ y: Int, _ dx: Int, _ dy: Int, _ half: Int) -> Float {
        let x0 = max(max(0, x - half), -dx), x1 = min(min(a.w, x + half), b.w - dx), y0 = max(max(0, y - half), -dy), y1 = min(min(a.h, y + half), b.h - dy)
        if x1 - x0 < half || y1 - y0 < half { return -1 }
        var ab = Float(0), aa = Float(1e-5), bb = Float(1e-5)
        a.v.withUnsafeBufferPointer { A in
            b.v.withUnsafeBufferPointer { B in
                for v in stride(from: y0, to: y1, by: 2) {
                    let p = v * a.w, q = (v + dy) * b.w + dx
                    for u in x0..<x1 { let s = A[p + u], t = B[q + u]; ab += s * t; aa += s * s; bb += t * t }
                }
            }
        }
        // a blank stretch matches anything, so it says nothing
        return aa / Float((x1 - x0) * (y1 - y0)) < 2e-5 ? -1 : ab / (aa * bb).squareRoot()
    }

    /// Each move as the middle one of its neighbours', which drops a tile that matched wrongly and fills one that couldn't.
    private static func eased(_ m: [[Float]], _ before: [[Float]]) -> [[Float]] {
        let ny = m.count, nx = m[0].count, known = m.joined().filter { !$0.isNaN }.sorted(), mid = known.isEmpty ? 0 : known[known.count / 2]
        let settled = (0..<ny).map { r in
            (0..<nx).map { c -> Float in
                for reach in 1...2 {
                    var near: [Float] = []
                    for v in max(0, r - reach)...min(ny - 1, r + reach) { for u in max(0, c - reach)...min(nx - 1, c + reach) where !m[v][u].isNaN { near.append(m[v][u]) } }
                    if near.count >= 3 { near.sort(); return near[near.count / 2] }
                }
                return before.isEmpty ? mid : before[r][c]
            }
        }
        return settled
    }

    /// Gives a shot the first one's exposure and colour, slowly across the card, from what most of each stretch says.
    private static func matched(_ shot: Pixels, to first: Pixels) -> Pixels {
        let w = 60, h = max(6, 60 * first.height / first.width), a = shrink(first, w, h), b = shrink(shot, w, h), W = first.width, H = first.height
        let gain = (0..<3).map { j -> Plane in
            let q = Plane((0..<w * h).map { clamp(a[j].v[$0] / max(0.02, b[j].v[$0]), 0.5, 2) }, w, h)
            // the middle value over a wide stretch isn't moved by a patch of shine
            var m = Plane(w, h)
            for y in 0..<h {
                for x in 0..<w {
                    var near: [Float] = []
                    for v in stride(from: max(0, y - 9), through: min(h - 1, y + 9), by: 3) { for u in stride(from: max(0, x - 9), through: min(w - 1, x + 9), by: 3) { near.append(q.v[v * w + u]) } }
                    near.sort()
                    m.v[y * w + x] = near[near.count / 2]
                }
            }
            return box(box(m, 4), 4)
        }
        var out = shot
        for y in 0..<H {
            let v = clamp((Float(y) + 0.5) * Float(h) / Float(H) - 0.5, 0, Float(h) - 1.001), yi = Int(v), fy = v - Float(yi)
            for x in 0..<W {
                let u = clamp((Float(x) + 0.5) * Float(w) / Float(W) - 0.5, 0, Float(w) - 1.001), xi = Int(u), fx = u - Float(xi), i = yi * w + xi, k = (y * W + x) * 4
                for j in 0..<3 {
                    let g = (gain[j].v[i] * (1 - fx) + gain[j].v[i + 1] * fx) * (1 - fy) + (gain[j].v[i + w] * (1 - fx) + gain[j].v[i + w + 1] * fx) * fy
                    out.data[k + j] = UInt8(min(255, Float(out.data[k + j]) * g + 0.5))
                }
            }
        }
        return out
    }
}
