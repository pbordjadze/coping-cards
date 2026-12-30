import Foundation

/// Where a card is in a photo: corners clockwise from the top left, as shares of the photo's width and height.
public struct Found: Sendable {
    public var quad: [Point]
    /// Nothing about the outline was doubtful.
    public var sure: Bool
}

public enum CardSize: String, CaseIterable, Sendable, Codable {
    case threeByFive = "3×5", fourBySix = "4×6", fiveByEight = "5×8", square = "Square"
    public var ratio: Double {
        switch self {
        case .threeByFive: 5.0 / 3
        case .fourBySix: 1.5
        case .fiveByEight: 1.6
        case .square: 1
        }
    }
}

private struct Edges {
    var light: [Float]
    var e: [Float]
    var ang: [Float]
    var vals: [Float]
    var w: Int
    var h: Int
}

private struct Line { var a: Double, b: Double, r: Double, t: Int }

private struct Candidate { var score: Double, q: [Point], sup: Double, lo: Double, w: Int }

extension Scan {
    /* Straight lines first (a Hough vote on colour edges), then every four of them that could be a card in
       perspective, scored by how much of each side really is an edge. Lines survive a thumb over one side
       and rounded corners, where following an outline does not. */
    public static func detect(_ img: Pixels) -> Found? {
        // the second map is blurrier and counts only strong edges, for grainy tables
        let a = findIn(edges(img, 420, 1), 0.6, 0.14), b = findIn(edges(img, 420, 2), 0.85, 0.6)
        guard var top = a ?? b else { return nil }
        if let a, let b { top = b.score > a.score * 1.1 ? b : a }
        let f = edges(img, 1200, 1), k = Double(f.w) / Double(top.w)
        let q = refine(top.q.map { Point($0.x * k, $0.y * k) }, f)
        let unit = q.map { Point(clamp($0.x / Double(f.w), 0, 1), clamp($0.y / Double(f.h), 0, 1)) }
        return Found(quad: order(unit, Double(img.width) / Double(img.height)), sure: top.sup > 0.7 && top.lo > 0.45)
    }

    private static func edges(_ img: Pixels, _ S: Int, _ soft: Int) -> Edges {
        let k = Double(S) / Double(max(img.width, img.height))
        let w = whole(Double(img.width) * k), h = whole(Double(img.height) * k)
        let P = shrink(img, w, h).map { box(box($0, soft), soft) }
        var mag = [Float](repeating: 0, count: w * h), ang = mag
        for y in 1..<(h - 1) {
            for x in 1..<(w - 1) {
                let i = y * w + x
                var xx: Float = 0, yy: Float = 0, xy: Float = 0
                for p in 0..<3 {
                    // relative to local brightness, so an edge in shadow counts as much as one in light
                    let m = 0.18 + P[p].v[i], gx = (P[p].v[i + 1] - P[p].v[i - 1]) / m, gy = (P[p].v[i + w] - P[p].v[i - w]) / m
                    xx += gx * gx; yy += gy * gy; xy += gx * gy
                }
                ang[i] = 0.5 * atan2(2 * xy, xx - yy)  // direction of strongest change, mod pi
                mag[i] = ((xx + yy + hypotf(xx - yy, 2 * xy)) / 2).squareRoot()
            }
        }
        // thin to ridges
        var e = [Float](repeating: 0, count: w * h), vals: [Float] = []
        for y in 2..<(h - 2) {
            for x in 2..<(w - 2) {
                let i = y * w + x, m = mag[i]
                if m < 0.025 { continue }
                let j = whole(sinf(ang[i])) * w + whole(cosf(ang[i]))
                if m >= mag[i + j], m >= mag[i - j] { e[i] = m; vals.append(m) }
            }
        }
        vals.sort()
        let light = (0..<w * h).map { luma(P[0].v[$0], P[1].v[$0], P[2].v[$0]) }
        return Edges(light: light, e: e, ang: ang, vals: vals, w: w, h: h)
    }

    private static func lines(_ E: Edges, _ strong: Float) -> [Line] {
        let w = E.w, h = E.h, NT = 180, diag = Int(hypot(Double(w), Double(h)).rounded(.up)), R = 2 * diag + 1
        var acc = [Float](repeating: 0, count: NT * R)
        let C = (0..<NT).map { cos(Double($0) * .pi / Double(NT)) }, N = (0..<NT).map { sin(Double($0) * .pi / Double(NT)) }
        for y in 0..<h {
            for x in 0..<w {
                let i = y * w + x
                if E.e[i] == 0 { continue }
                let v = min(1, E.e[i] / strong), t0 = whole(Double(E.ang[i]) * Double(NT) / .pi)
                for d in -4...4 {
                    let t = (t0 + d + 2 * NT) % NT
                    acc[t * R + whole(Double(x) * C[t] + Double(y) * N[t]) + diag] += v
                }
            }
        }
        var out: [Line] = []
        for _ in 0..<26 {
            var best: Float = 0, bi = -1
            for i in 1..<(acc.count - 1) {
                let v = acc[i] + 0.5 * (acc[i - 1] + acc[i + 1])
                if v > best { best = v; bi = i }
            }
            if Double(best) < Double(max(w, h)) * 0.06 { break }
            let t = bi / R, r = bi - t * R - diag
            out.append(Line(a: C[t], b: N[t], r: Double(r), t: t))
            for d in -6...6 {
                var u = t + d, rr = r
                if u < 0 || u >= NT { u = (u + NT) % NT; rr = -r }
                for s in -5...5 {
                    let q = rr + diag + s
                    if q >= 0, q < R { acc[u * R + q] = 0 }
                }
            }
        }
        return out
    }

    /// The share of the side with an edge running along it.
    private static func support(_ E: Edges, _ strong: Float, _ p: Point, _ q: Point) -> Double {
        let w = E.w, h = E.h, L = hypot(q.x - p.x, q.y - p.y), n = max(8, whole(L / 3))
        let nx = -(q.y - p.y) / L, ny = (q.x - p.x) / L
        var s = 0.0, c = 0.0
        for i in 1..<n {
            let x = p.x + (q.x - p.x) * Double(i) / Double(n), y = p.y + (q.y - p.y) * Double(i) / Double(n)
            c += 1
            if x < 2 || y < 2 || x > Double(w - 3) || y > Double(h - 3) { continue }
            var m = 0.0
            for o in -2...2 {
                let j = whole(y + ny * Double(o)) * w + whole(x + nx * Double(o))
                if j >= 0, j < E.e.count, E.e[j] > 0 {
                    m = max(m, Double(min(1, E.e[j] / strong)) * abs(Double(cosf(E.ang[j])) * nx + Double(sinf(E.ang[j])) * ny))
                }
            }
            s += m > 0.35 ? 0.5 + m / 2 : 0
        }
        return s / c
    }

    /// Paper is usually lighter just inside its edge than the table just outside.
    private static func lighter(_ E: Edges, _ q: [Point]) -> Double {
        let cx = q.reduce(0) { $0 + $1.x } / 4, cy = q.reduce(0) { $0 + $1.y } / 4
        var inn = 0.0, out = 0.0, cnt = 0.0
        for i in 0..<4 {
            let p = q[i], n = q[(i + 1) % 4]
            for step in 0..<6 {
                let f = 0.15 + 0.14 * Double(step), x = p.x + (n.x - p.x) * f, y = p.y + (n.y - p.y) * f
                let L = max(hypot(x - cx, y - cy), 1e-6), ux = (x - cx) / L * 6, uy = (y - cy) / L * 6
                let X = whole(x + ux), Y = whole(y + uy), U = whole(x - ux), V = whole(y - uy)
                if min(X, Y, U, V) < 0 || max(X, U) >= E.w || max(Y, V) >= E.h { continue }
                inn += Double(E.light[V * E.w + U]); out += Double(E.light[Y * E.w + X]); cnt += 1
            }
        }
        return cnt > 0 ? clamp((inn - out) / cnt * 3, -0.25, 0.25) : 0
    }

    private static func findIn(_ E: Edges, _ pct: Double, _ cap: Float) -> Candidate? {
        if E.vals.count < 60 { return nil }
        let w = Double(E.w), h = Double(E.h), NT = 180
        let strong = clamp(E.vals[Int(Double(E.vals.count) * pct)], 0.03, cap), lines = lines(E, strong), n = lines.count
        func da(_ p: Int, _ q: Int) -> Int { let d = abs(lines[p].t - lines[q].t); return min(d, NT - d) }
        var corners = [Point?](repeating: nil, count: n * n), pairs: [(Int, Int)] = []
        for i in 0..<n {
            for j in 0..<n where i != j {
                let p = lines[i], q = lines[j], d = p.a * q.b - q.a * p.b
                if abs(d) >= 0.2 { corners[i * n + j] = Point((p.r * q.b - q.r * p.b) / d, (p.a * q.r - q.a * p.r) / d) }
                if i < j, da(i, j) < 28 { pairs.append((i, j)) }
            }
        }
        var top: Candidate?
        for (a, b) in pairs {
            for (c, d) in pairs {
                if a >= c || da(a, c) < 55 || da(b, d) < 55 || da(a, d) < 55 || da(b, c) < 55 { continue }
                guard let q0 = corners[a * n + c], let q1 = corners[c * n + b], let q2 = corners[b * n + d], let q3 = corners[d * n + a] else { continue }
                let q = [q0, q1, q2, q3]
                if q.contains(where: { $0.x < -w * 0.03 || $0.y < -h * 0.03 || $0.x > w * 1.03 || $0.y > h * 1.03 }) { continue }
                var A = 0.0, len = [0.0, 0, 0, 0], left = 0
                for i in 0..<4 {
                    let p = q[i], n = q[(i + 1) % 4], m = q[(i + 2) % 4]
                    A += p.x * n.y - n.x * p.y
                    len[i] = hypot(n.x - p.x, n.y - p.y)
                    if (n.x - p.x) * (m.y - n.y) - (n.y - p.y) * (m.x - n.x) > 0 { left += 1 }
                }
                A = abs(A) / 2 / (w * h)
                if A < 0.07 || (left != 0 && left != 4) { continue }
                let s1 = (len[0] + len[2]) / 2, s2 = (len[1] + len[3]) / 2, ratio = max(s1, s2) / min(s1, s2)
                if ratio > 2.6 || min(len[0], len[2]) / max(len[0], len[2]) < 0.5 || min(len[1], len[3]) / max(len[1], len[3]) < 0.5 { continue }
                let sup = (0..<4).map { support(E, strong, q[$0], q[($0 + 1) % 4]) }
                let lo = sup.min()!, mean = sup.reduce(0, +) / 4
                if mean < 0.4 { continue }
                let fit = exp(-pow((ratio - 1.6) / 0.45, 2))
                let score = pow(mean * 0.7 + lo * 0.3, 2) * (0.75 + 0.25 * fit) * pow(A, 0.3) * (1 + lighter(E, q))
                if score > top?.score ?? 0 { top = Candidate(score: score, q: q, sup: mean, lo: lo, w: E.w) }
            }
        }
        return top
    }

    /// Refit each side to the edge points beside it (least squares), then meet the sides again.
    private static func refine(_ q: [Point], _ E: Edges) -> [Point] {
        let w = E.w, h = E.h
        let L: [(a: Double, b: Double, r: Double)] = (0..<4).map { i in
            let p = q[i], n = q[(i + 1) % 4], len = hypot(n.x - p.x, n.y - p.y), nx = -(n.y - p.y) / len, ny = (n.x - p.x) / len
            var pts: [Point] = []
            for s in stride(from: len * 0.06, to: len * 0.94, by: 1) {
                var bm = 0.0, bp: Point?
                for o in -7...7 {
                    let x = whole(p.x + (n.x - p.x) * s / len + nx * Double(o)), y = whole(p.y + (n.y - p.y) * s / len + ny * Double(o))
                    if x < 0 || y < 0 || x >= w || y >= h { continue }
                    let j = y * w + x, m = Double(E.e[j]) * abs(Double(cosf(E.ang[j])) * nx + Double(sinf(E.ang[j])) * ny)
                    if m > bm { bm = m; bp = Point(Double(x), Double(y)) }
                }
                if let bp { pts.append(bp) }
            }
            var a = nx, b = ny, r = nx * p.x + ny * p.y, use = pts
            for it in 0..<3 where use.count > 12 {
                let c = Double(use.count), mx = use.reduce(0) { $0 + $1.x } / c, my = use.reduce(0) { $0 + $1.y } / c
                var xx = 0.0, yy = 0.0, xy = 0.0
                for t in use { let u = t.x - mx, v = t.y - my; xx += u * u; yy += v * v; xy += u * v }
                let th = 0.5 * atan2(2 * xy, xx - yy)
                a = -sin(th); b = cos(th); r = a * mx + b * my
                use = pts.filter { abs(a * $0.x + b * $0.y - r) < (it > 0 ? 1.5 : 3) }
            }
            return (a, b, r)
        }
        let out: [Point] = (0..<4).map { i in
            let l = L[i], m = L[(i + 3) % 4], d = m.a * l.b - l.a * m.b
            return Point((m.r * l.b - l.r * m.b) / d, (m.a * l.r - l.a * m.r) / d)
        }
        return zip(out, q).allSatisfy { hypot($0.x - $1.x, $0.y - $1.y) < 30 } ? out : q
    }

    /// Corners clockwise from the top left as you look at the photo.
    static func order(_ q: [Point], _ asp: Double) -> [Point] {
        let cx = q.reduce(0) { $0 + $1.x } / 4, cy = q.reduce(0) { $0 + $1.y } / 4
        let s = q.sorted { atan2($0.y - cy, ($0.x - cx) * asp) < atan2($1.y - cy, ($1.x - cx) * asp) }
        let k = s.indices.min { s[$0].x * asp + s[$0].y < s[$1].x * asp + s[$1].y }!
        return Array(s[k...] + s[..<k])
    }

    /* The real proportions of the card, undoing the perspective (assumes the lens looks through the middle
       of the photo). Returns width / height. */
    static func proportions(_ quad: [Point], _ W: Double, _ H: Double) -> Double {
        typealias V = SIMD3<Double>
        let p = quad.map { V(($0.x - 0.5) * W, ($0.y - 0.5) * H, 1) }
        let m1 = p[0], m2 = p[1], m4 = p[2], m3 = p[3]
        func X(_ a: V, _ b: V) -> V { V(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x) }
        func D(_ a: V, _ b: V) -> Double { (a * b).sum() }
        let k2 = D(X(m1, m4), m3) / D(X(m2, m4), m3), k3 = D(X(m1, m4), m2) / D(X(m3, m4), m2)
        let n2 = m2 * k2 - m1, n3 = m3 * k3 - m1
        func d(_ a: Int, _ b: Int) -> Double { hypot((quad[a].x - quad[b].x) * W, (quad[a].y - quad[b].y) * H) }
        let flat = (d(0, 1) + d(3, 2)) / (d(0, 3) + d(1, 2)), D0 = max(W, H)
        var f2 = -(n2.x * n3.x + n2.y * n3.y) / (n2.z * n3.z)
        // too little perspective to measure the lens: assume an ordinary phone lens
        if !(abs(n2.z) > 0.05 && abs(n3.z) > 0.05 && f2 > pow(0.5 * D0, 2) && f2 < pow(1.6 * D0, 2)) { f2 = pow(0.7 * D0, 2) }  // an iPhone's main camera, 24 to 26 mm
        let r = (((n2.x * n2.x + n2.y * n2.y) / f2 + n2.z * n2.z) / ((n3.x * n3.x + n3.y * n3.y) / f2 + n3.z * n3.z)).squareRoot()
        return r > 0.3 && r < 3.5 && abs(log(r / flat)) < 0.7 ? r : flat
    }

    public static func guessSize(_ quad: [Point], width: Int, height: Int) -> (size: CardSize, upright: Bool, ratio: Double) {
        let r = proportions(quad, Double(width), Double(height)), l = max(r, 1 / r)
        return (l < 1.2 ? .square : l < 1.583 ? .fourBySix : .threeByFive, r < 1, r)
    }

    /// How long the straightened card should be to keep the photo's detail: its longest edge there, within reason.
    public static func fullLong(_ quad: [Point], width: Int, height: Int, most: Int = 3600) -> Int {
        let edges = (0..<4).map { hypot((quad[$0].x - quad[($0 + 1) % 4].x) * Double(width), (quad[$0].y - quad[($0 + 1) % 4].y) * Double(height)) }
        return clamp(Int(edges.max()! * 1.05), 1800, most)
    }

    /// Output pixel to source pixel.
    static func homography(_ q: [Point], _ w: Double, _ h: Double) -> [Double] {
        let sx = q[0].x - q[1].x + q[2].x - q[3].x, sy = q[0].y - q[1].y + q[2].y - q[3].y
        let a1 = q[1].x - q[2].x, a2 = q[3].x - q[2].x, b1 = q[1].y - q[2].y, b2 = q[3].y - q[2].y, d = a1 * b2 - a2 * b1
        let g = (sx * b2 - a2 * sy) / d, i = (a1 * sy - sx * b1) / d
        return [(q[1].x - q[0].x + g * q[1].x) / w, (q[3].x - q[0].x + i * q[3].x) / h, q[0].x,
                (q[1].y - q[0].y + g * q[1].y) / w, (q[3].y - q[0].y + i * q[3].y) / h, q[0].y, g / w, i / h]
    }

    public static func straighten(_ img: Pixels, _ quad: [Point], size: CardSize, long: Int, upright: Bool) -> Pixels {
        let short = whole(Double(long) / size.ratio), w = upright ? short : long, h = upright ? long : short
        // a hair inside the edge, so no line of table shows
        let cx = quad.reduce(0) { $0 + $1.x } / 4, cy = quad.reduce(0) { $0 + $1.y } / 4, W = img.width, H = img.height
        let q = quad.map { Point(($0.x + (cx - $0.x) * 0.015) * Double(W), ($0.y + (cy - $0.y) * 0.015) * Double(H)) }
        let M = homography(q, Double(w), Double(h))
        let ss = clamp(Int((hypot(q[1].x - q[0].x, q[1].y - q[0].y) / Double(w)).rounded(.up)), 1, 4), n = Float(ss * ss)
        var out = Pixels(width: w, height: h)
        img.data.withUnsafeBufferPointer { data in
            out.data.withUnsafeMutableBufferPointer { out in
                @inline(__always) func at(_ x: Int, _ y: Int) -> SIMD4<Float> {
                    let i = (clamp(y, 0, H - 1) * W + clamp(x, 0, W - 1)) * 4
                    return SIMD4(Float(data[i]), Float(data[i + 1]), Float(data[i + 2]), 255)
                }
                // Catmull-Rom, which keeps a pen line's edge where a straight blend would soften it
                @inline(__always) func curve(_ a: SIMD4<Float>, _ b: SIMD4<Float>, _ c: SIMD4<Float>, _ d: SIMD4<Float>, _ t: Float) -> SIMD4<Float> {
                    let p = c - a, q = 2 * a - 5 * b + 4 * c - d, r = 3 * (b - c) + d - a
                    return b + 0.5 * t * (p + t * (q + t * r))
                }
                for y in 0..<h {
                    for x in 0..<w {
                        var s = SIMD4<Float>(repeating: 0)
                        if ss == 1 {
                            let u = Double(x) + 0.5, v = Double(y) + 0.5, z = M[6] * u + M[7] * v + 1
                            let X = (M[0] * u + M[1] * v + M[2]) / z - 0.5, Y = (M[3] * u + M[4] * v + M[5]) / z - 0.5, xi = Int(X.rounded(.down)), yi = Int(Y.rounded(.down)), fx = Float(X - Double(xi)), fy = Float(Y - Double(yi))
                            @inline(__always) func row(_ v: Int) -> SIMD4<Float> { curve(at(xi - 1, v), at(xi, v), at(xi + 1, v), at(xi + 2, v), fx) }
                            s = curve(row(yi - 1), row(yi), row(yi + 1), row(yi + 2), fy)
                            let o = (y * w + x) * 4
                            for j in 0..<4 { out[o + j] = UInt8(clamp(s[j] + 0.5, 0, 255)) }
                            continue
                        }
                        for sy in 0..<ss {
                            for sx in 0..<ss {
                                let u = Double(x) + (Double(sx) + 0.5) / Double(ss), v = Double(y) + (Double(sy) + 0.5) / Double(ss)
                                let z = M[6] * u + M[7] * v + 1
                                let X = clamp((M[0] * u + M[1] * v + M[2]) / z - 0.5, 0, Double(W) - 1.001)
                                let Y = clamp((M[3] * u + M[4] * v + M[5]) / z - 0.5, 0, Double(H) - 1.001)
                                let xi = Int(X), yi = Int(Y), fx = Float(X - Double(xi)), fy = Float(Y - Double(yi)), i = (yi * W + xi) * 4
                                @inline(__always) func at(_ i: Int) -> SIMD4<Float> { SIMD4(Float(data[i]), Float(data[i + 1]), Float(data[i + 2]), 255) }
                                s += (at(i) * (1 - fx) + at(i + 4) * fx) * (1 - fy) + (at(i + W * 4) * (1 - fx) + at(i + W * 4 + 4) * fx) * fy
                            }
                        }
                        let o = (y * w + x) * 4
                        for j in 0..<4 { out[o + j] = UInt8(min(255, s[j] / n + 0.5)) }
                    }
                }
            }
        }
        return out
    }
}
