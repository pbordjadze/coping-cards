import Foundation

public enum Look: String, CaseIterable, Sendable, Codable { case photo, clean, graphic, ink }
public enum Paper: String, CaseIterable, Sendable, Codable { case white, cream, own }

public struct Cleaned: Sendable {
    public var image: Pixels
    /// The share of the card that is blank paper; under 0.22 the light was left as it was.
    public var blank: Double
}

/// The scanning itself: find the card in a photo, straighten it, even out the light, and clean it.
/// Grew from the web page's scan.js, and now goes further: coloured paper and full detail are kept here.
public enum Scan {}

private struct PaperLight { var bg: [Plane]; var paper: Tint; var share: Double }
private struct Patch { var x: Double, y: Double, c: [Double], l: Double, wt = 1.0 }

extension Scan {
    private static func terms(_ x: Double, _ y: Double) -> [Double] { [1, x, y, x * x, x * y, y * y] }

    /// Weighted least squares, 6 terms.
    private static func solve(_ B: [Patch], _ key: (Patch) -> Double) -> [Double] {
        var M = [[Double]](repeating: [Double](repeating: 0, count: 7), count: 6)
        for b in B {
            let t = terms(b.x, b.y), v = key(b)
            for i in 0..<6 {
                for j in 0..<6 { M[i][j] += b.wt * t[i] * t[j] }
                M[i][6] += b.wt * t[i] * v
            }
        }
        for i in 0..<6 { M[i][i] += i > 0 ? 0.02 * Double(B.count) : 1e-6 }
        for i in 0..<6 {
            M.swapAt(i, (i..<6).max { abs(M[$0][i]) < abs(M[$1][i]) }!)
            for r in 0..<6 where r != i {
                let f = M[r][i] / M[i][i]
                for c in i..<7 { M[r][c] -= f * M[i][c] }
            }
        }
        return (0..<6).map { M[$0][6] / M[$0][$0] }
    }

    private static func mid<T: Comparable>(_ a: [T], _ f: Double = 0.5) -> T { a.sorted()[Int(Double(a.count - 1) * f)] }

    /* Works out what blank paper would look like at every point of the card, painted areas included, then
       divides by it. That is white balance and shadow removal at once.
       1. a smooth surface through the brightest, paper-coloured patches (carries on under solid paint);
       2. from there, flood across everything that changes gently and keeps the paper's hue: a shadow fades
          in, a pen line or a painted edge does not;
       3. local where paper was found, the surface elsewhere. */
    private static func paperLight(_ img: Pixels) -> PaperLight {
        let k = 220 / Double(max(img.width, img.height)), w = max(8, whole(Double(img.width) * k)), h = max(8, whole(Double(img.height) * k)), n = w * h
        let P = shrink(img, w, h), L = (0..<n).map { luma(P[0].v[$0], P[1].v[$0], P[2].v[$0]) }
        var B: [Patch] = []
        for y in stride(from: 0, through: h - 10, by: 10) {
            for x in stride(from: 0, through: w - 10, by: 10) {
                var id: [Int] = []
                for v in y..<(y + 10) { for u in x..<(x + 10) { id.append(v * w + u) } }
                id.sort { L[$0] > L[$1] }
                let c = P.map { p in id[4..<20].reduce(0) { $0 + Double(p.v[$1]) } / 16 }
                B.append(Patch(x: (Double(x) + 5) / Double(w) * 2 - 1, y: (Double(y) + 5) / Double(h) * 2 - 1, c: c, l: 0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]))
            }
        }
        func at(_ c: [Double], _ x: Double, _ y: Double) -> Double { zip(c, terms(x, y)).reduce(0) { $0 + $1.0 * $1.1 } }
        // paper = bright and not very coloured: start from the best tenth and let the fit gather the rest
        let top = mid(B.map(\.l), 0.9), start = B.filter { $0.l > top * 0.9 }
        var hue = [mid(start.map { $0.c[0] / $0.l }), mid(start.map { $0.c[2] / $0.l })]
        for i in B.indices { B[i].wt = B[i].l > top * 0.75 ? 1 : 0.05 }
        for _ in 0..<10 {
            let co = solve(B) { $0.l }
            var inl: [Patch] = []
            for i in B.indices {
                let b = B[i], r = b.l / max(0.05, at(co, b.x, b.y)), dc = hypot(b.c[0] / b.l - hue[0], b.c[2] / b.l - hue[1])
                B[i].wt = exp(-pow(max(0, 1 - r) / 0.05, 2)) * exp(-pow(dc / 0.09, 2)) + 0.002
                if B[i].wt > 0.5 { inl.append(b) }
            }
            if inl.count > 5 { hue = [mid(inl.map { $0.c[0] / $0.l }), mid(inl.map { $0.c[2] / $0.l })] }
        }
        /* Painted edge to edge: with no blank paper to measure, only set the brightest point to white and
           leave the light alone. Paper is the bright patches whose hues agree. */
        let share = Double(B.filter { $0.wt > 0.4 }.count) / Double(B.count)
        if share < 0.22 {
            let wp = clamp(mid(L, 0.985), 0.2, 1)
            return PaperLight(bg: [Plane](repeating: Plane(w, h, fill: wp), count: 3), paper: Tint(wp, wp, wp), share: share)
        }
        let pc = (0..<3).map { j in solve(B) { $0.c[j] } }
        var prior = [Plane](repeating: Plane(w, h), count: 3), mask = Plane(w, h), stack: [Int] = []
        let lmin = Float(0.25 * mid(B.filter { $0.wt > 0.5 }.map(\.l) + [top]))
        func same(_ i: Int) -> Bool { let l = L[i] + 1e-4; return hypotf(P[0].v[i] / l - Float(hue[0]), P[2].v[i] / l - Float(hue[1])) < 0.13 }
        for y in 0..<h {
            for x in 0..<w {
                let i = y * w + x, u = (Double(x) + 0.5) / Double(w) * 2 - 1, v = (Double(y) + 0.5) / Double(h) * 2 - 1
                for j in 0..<3 { prior[j].v[i] = Float(clamp(at(pc[j], u, v), top * 0.3, 1.1)) }
                let r = L[i] / luma(prior[0].v[i], prior[1].v[i], prior[2].v[i])
                if r > 0.95, r < 1.12, same(i) { mask.v[i] = 1; stack.append(i) }
            }
        }
        while let i = stack.popLast() {
            let x = i % w
            // next door, or a short hop over a printed rule or thin pen line
            for s in [1, 4] {
                for j in [x >= s ? i - s : -1, x < w - s ? i + s : -1, i - s * w, i + s * w]
                where j >= 0 && j < n && mask.v[j] == 0 && L[j] > lmin && abs(L[j] / L[i] - 1) < (s == 1 ? 0.055 : 0.09) && same(j) {
                    mask.v[j] = 1
                    stack.append(j)
                }
            }
        }
        // step back from anything drawn, so ink does not darken the estimate beside it
        let er = box(mask, 1).map { $0 > 0.99 ? 1 : 0 }, keep = er.v.reduce(0, +) > Float(n) * 0.03 ? er : mask
        let m1 = box(box(keep, 3), 3), m2 = box(box(keep, 14), 14)
        let bg = (0..<3).map { j -> Plane in
            // blur the ratio to the prior rather than the light itself, so gaps follow the prior's slope
            let q = Plane((0..<n).map { keep.v[$0] * P[j].v[$0] / prior[j].v[$0] }, w, h), a = box(box(q, 3), 3), b = box(box(q, 14), 14)
            return Plane((0..<n).map { i -> Float in
                let far: Float = (b.v[i] + 0.03) / (m2.v[i] + 0.03), top: Float = a.v[i] + 0.04 * far, under: Float = m1.v[i] + 0.04
                return prior[j].v[i] * top / under
            }, w, h)
        }
        return PaperLight(bg: bg, paper: Tint(mid(bg[0].v), mid(bg[1].v), mid(bg[2].v)), share: share)
    }

    /// What to do with this card's paper: white paper is made white, coloured paper keeps its colour.
    /// Indoor light yellows white paper by up to about 0.3; it hardly ever turns it blue, pink or green.
    public static func suggestedPaper(_ flat: Pixels) -> Paper {
        let lit = paperLight(flat), p = lit.paper, most = max(p.r, p.g, p.b), c = (most - min(p.r, p.g, p.b)) / max(most, 0.01)
        let warm = p.r >= p.g && p.g >= p.b
        return lit.share >= 0.22 && c > (warm ? 0.36 : 0.13) ? .own : .white
    }

    /// For a card whose light was evened with a blank sheet: there is nothing left to measure or guess.
    private static var even: PaperLight { PaperLight(bg: [Plane](repeating: Plane(8, 8, fill: 0.98), count: 3), paper: Tint(0.98, 0.98, 0.98), share: 1) }

    /// bright and colour: -1...1. `evened` says a blank sheet already did the light.
    public static func clean(_ img: Pixels, look: Look = .clean, paper: Paper = .white, bright: Double = 0, colour: Double = 0, evened: Bool = false) -> Cleaned {
        let W = img.width, H = img.height, n = W * H, lit = evened ? even : paperLight(img), w = lit.bg[0].w, h = lit.bg[0].h
        /* The paper's own colour, for a card that keeps it: put back while evening the light rather than at the end,
           so a white strip on blue paper stays white. Scaled to leave room for what is brighter than the paper. */
        var own: [Float] = [1, 1, 1]
        if paper == .own {
            let lp = max(lit.paper.light, 0.05), small = shrink(img, w, h)
            let over = (0..<w * h).map { luma(small[0].v[$0], small[1].v[$0], small[2].v[$0]) / max(0.05, luma(lit.bg[0].v[$0], lit.bg[1].v[$0], lit.bg[2].v[$0])) }
            let room = clamp(0.98 / mid(over, 0.985), 0.5, 0.95)
            own = [lit.paper.r, lit.paper.g, lit.paper.b].map { clamp($0 / lp * room, 0, 1) }
        }
        let cream: [Float] = [1, 0.976, 0.925]
        var F = [Float](repeating: 0, count: n * 3), hist = [Int](repeating: 0, count: 256)
        F.withUnsafeMutableBufferPointer { F in
            img.data.withUnsafeBufferPointer { D in
                for j in 0..<3 {
                    lit.bg[j].v.withUnsafeBufferPointer { b in
                        for y in 0..<H {
                            let v = clamp((Float(y) + 0.5) * Float(h) / Float(H) - 0.5, 0, Float(h) - 1.001), yi = Int(v), fy = v - Float(yi)
                            for x in 0..<W {
                                let u = clamp((Float(x) + 0.5) * Float(w) / Float(W) - 0.5, 0, Float(w) - 1.001), xi = Int(u), fx = u - Float(xi), i = yi * w + xi, k = y * W + x
                                let l = (b[i] * (1 - fx) + b[i + 1] * fx) * (1 - fy) + (b[i + w] * (1 - fx) + b[i + w + 1] * fx) * fy
                                F[k * 3 + j] = min(1.08, Float(D[k * 4 + j]) / 255 / l * own[j])
                            }
                        }
                    }
                }
            }
            for k in 0..<n { hist[clamp(whole(luma(F[k * 3], F[k * 3 + 1], F[k * 3 + 2]) * 255), 0, 255)] += 1 }
        }
        // how dark the darkest ink got, to bring pen lines back to full strength
        var s = 0, dark = 0
        while dark < 255 { s += hist[dark]; if Double(s) >= Double(n) * 0.006 { break }; dark += 1 }
        let gain: Float = look == .photo ? 1.02 : clamp(0.92 / (1 - Float(dark) / 255 + 1e-3), 1, look == .graphic ? 1.4 : 1.28)
        let sat: Float = (look == .photo ? 1 : look == .graphic ? 1.18 : 1.1) * (1 + 0.6 * Float(colour))
        let gam = powf(2, -Float(bright) * 0.8), white: Float = look == .photo || paper == .own ? 0 : 1
        F.withUnsafeMutableBufferPointer { F in
            for k in stride(from: 0, to: n * 3, by: 3) {
                let r = F[k], g = F[k + 1], b = F[k + 2], l = luma(r, g, b), c = max(r, g, b) - min(r, g, b)
                // nearly paper: let it be paper (takes out grain and the last of the shading, leaves pale colour alone)
                let t = white * smooth(0.84, 0.94, l) * (1 - smooth(0.035, 0.085, c))
                for j in 0..<3 {
                    var v = l + (F[k + j] - l) * sat
                    v = 1 - (1 - v) * gain
                    v = clamp(v + (1 - v) * t, 0, 1)
                    F[k + j] = gam == 1 ? v : powf(v, gam)
                }
            }
        }
        var out: Pixels
        switch look {
        case .graphic: out = flatten(F, W, H)
        case .ink:
            let l = Plane((0..<n).map { luma(F[$0 * 3], F[$0 * 3 + 1], F[$0 * 3 + 2]) }, W, H), m = box(l, whole(Double(max(W, H)) / 60))
            for k in 0..<n {
                let at = clamp(m.v[k] * 0.86, 0.3, 0.64) - Float(bright) * 0.12, v = 0.07 + 0.93 * smooth(at - 0.12, at + 0.08, l.v[k])
                F[k * 3] = v; F[k * 3 + 1] = v; F[k * 3 + 2] = v
            }
            out = pixels(F, W, H)
        case .photo, .clean:
            sharpen(&F, W, H, look == .photo ? 0.35 : 0.6)
            out = pixels(F, W, H)
        }
        if paper == .cream {
            for k in 0..<n { for j in 0..<3 { out.data[k * 4 + j] = UInt8(Float(out.data[k * 4 + j]) * cream[j] + 0.5) } }
        }
        return Cleaned(image: out, blank: lit.share)
    }

    private static func pixels(_ F: [Float], _ W: Int, _ H: Int) -> Pixels {
        var out = Pixels(width: W, height: H)
        out.data.withUnsafeMutableBufferPointer { o in
            for k in 0..<(W * H) { for j in 0..<3 { o[k * 4 + j] = byte(F[k * 3 + j]) }; o[k * 4 + 3] = 255 }
        }
        return out
    }

    private static func sharpen(_ F: inout [Float], _ W: Int, _ H: Int, _ amt: Float) {
        let l = Plane((0..<W * H).map { luma(F[$0 * 3], F[$0 * 3 + 1], F[$0 * 3 + 2]) }, W, H), b = box(box(l, 1), 1)
        F.withUnsafeMutableBufferPointer { F in
            for k in 0..<(W * H) {
                let e = l.v[k] - b.v[k], d = (e < 0 ? -1 : 1) * max(0, abs(e) - 0.012) * amt
                for j in 0..<3 { F[k * 3 + j] = clamp(F[k * 3 + j] + d, 0, 1) }
            }
        }
    }

    /// The strongest colours on a cleaned card, for backgrounds that suit it.
    public static func colours(_ img: Pixels, max most: Int = 4) -> [Tint] {
        var m: [Int: (r: Int, g: Int, b: Int, n: Int)] = [:]
        let D = img.data
        for i in stride(from: 0, to: D.count, by: 28) {
            let r = Int(D[i]), g = Int(D[i + 1]), b = Int(D[i + 2])
            if Swift.max(r, g, b) - min(r, g, b) < 45 || D[i + 3] < 200 { continue }
            let k = (r >> 5) * 64 + (g >> 5) * 8 + (b >> 5), e = m[k] ?? (0, 0, 0, 0)
            m[k] = (e.r + r, e.g + g, e.b + b, e.n + 1)
        }
        var out: [Tint] = []
        for (_, e) in m.sorted(by: { ($0.value.n, $0.key) > ($1.value.n, $1.key) }) {
            let n = Float(e.n) * 255, c = Tint(Float(e.r) / n, Float(e.g) / n, Float(e.b) / n)
            func far(_ o: Tint) -> Bool { ((o.r - c.r) * (o.r - c.r) + (o.g - c.g) * (o.g - c.g) + (o.b - c.b) * (o.b - c.b)).squareRoot() > 75.0 / 255 }
            if Double(e.n) > Double(D.count) / 28 * 0.002, out.allSatisfy(far) { out.append(c) }
            if out.count >= most { break }
        }
        return out
    }
}
