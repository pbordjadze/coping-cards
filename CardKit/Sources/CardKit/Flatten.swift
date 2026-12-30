import Foundation

private struct Swatch { var c: SIMD3<Float>; var n: Float }

extension Scan {
    /// A colour as the eye weighs it: lightness, then two differences.
    @inline(__always) private static func seen(_ c: SIMD3<Float>) -> SIMD3<Float> {
        let y = luma(c.x, c.y, c.z)
        return SIMD3(y * 0.85, (c.x - y) * 1.5, (c.z - y) * 1.2)
    }
    @inline(__always) private static func gap(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> Float { let d = a - b; return (d * d).sum() }
    @inline(__always) private static func nearest(_ q: SIMD3<Float>, _ Q: [SIMD3<Float>]) -> Int {
        var bi = 0, bd: Float = 9
        for i in Q.indices { let d = gap(Q[i], q); if d < bd { bd = d; bi = i } }
        return bi
    }

    /// Colours seen in calm areas, most common first, merging those that look alike; paper white is always one.
    private static func palette(_ K: [Plane], _ calm: [Float]) -> [SIMD3<Float>] {
        var cells: [Int: Swatch] = [:]
        for k in stride(from: 0, to: calm.count, by: 3) where calm[k] < 0.0012 {
            let c = SIMD3(K[0].v[k], K[1].v[k], K[2].v[k])
            let key = Int(c.x * 15.99) * 256 + Int(c.y * 15.99) * 16 + Int(c.z * 15.99), e = cells[key] ?? Swatch(c: .zero, n: 0)
            cells[key] = Swatch(c: e.c + c, n: e.n + 1)
        }
        let list = cells.sorted { ($0.value.n, $0.key) > ($1.value.n, $1.key) }.map { Swatch(c: $0.value.c / $0.value.n, n: $0.value.n) }
        let total = list.reduce(0) { $0 + $1.n }
        var pal: [SIMD3<Float>] = [SIMD3(1, 1, 1)]
        for e in list where e.n > total * 0.0012 && pal.count < 14 && pal.allSatisfy({ gap(seen($0), seen(e.c)) > 0.026 }) { pal.append(e.c) }
        for _ in 0..<4 {  // settle each colour on the average of what it covers
            let Q = pal.map(seen)
            var acc = [Swatch](repeating: Swatch(c: .zero, n: 0), count: pal.count)
            for e in list { let i = nearest(seen(e.c), Q); acc[i].c += e.c * e.n; acc[i].n += e.n }
            for i in pal.indices.dropFirst() where acc[i].n > 0 { pal[i] = acc[i].c / acc[i].n }
        }
        return pal
    }

    /* Paper drawing to flat colour. A Kuwahara filter (each pixel takes the calmest of the four squares it
       touches) evens out paint and snaps edges; the card's own main colours are then picked and every pixel
       given one, at twice the size, so the edges come back smooth. */
    static func flatten(_ F: [Float], _ W: Int, _ H: Int) -> Pixels {
        let n = W * H, d = max(1, max(2, whole(Double(max(W, H)) / 600)) >> 1)
        let pl = (0..<3).map { j in Plane((0..<n).map { F[$0 * 3 + j] }, W, H) }
        let l = Plane((0..<n).map { luma(pl[0].v[$0], pl[1].v[$0], pl[2].v[$0]) }, W, H)
        let m = box(l, d), sq = box(l.map { $0 * $0 }, d), av = pl.map { box($0, d) }
        var K = [Plane](repeating: Plane(W, H), count: 3), calm = [Float](repeating: 0, count: n)
        for y in 0..<H {
            for x in 0..<W {
                var bv: Float = 9, bi = 0
                let k = y * W + x
                for q in 0..<4 {
                    let i = clamp(y + (q & 2 != 0 ? d : -d), 0, H - 1) * W + clamp(x + (q & 1 != 0 ? d : -d), 0, W - 1), v = sq.v[i] - m.v[i] * m.v[i]
                    if v < bv { bv = v; bi = i }
                }
                calm[k] = bv
                for j in 0..<3 { K[j].v[k] = av[j].v[bi] }
            }
        }
        let pal = palette(K, calm), Q = pal.map(seen), S = K.map { box($0, 1) }
        let soft = (0..<n).map { SIMD3(S[0].v[$0], S[1].v[$0], S[2].v[$0]) }
        var out = Pixels(width: W, height: H)
        out.data.withUnsafeMutableBufferPointer { out in
            for y in 0..<H {
                for x in 0..<W {
                    var sum = SIMD3<Float>.zero
                    for s in 0..<4 {
                        let u = clamp(Float(x) + (s & 1 != 0 ? 0.25 : -0.25), 0, Float(W) - 1.001), v = clamp(Float(y) + (s & 2 != 0 ? 0.25 : -0.25), 0, Float(H) - 1.001)
                        let xi = Int(u), yi = Int(v), fx = u - Float(xi), fy = v - Float(yi), i = yi * W + xi
                        let a = soft[i] * (1 - fx) + soft[i + 1] * fx, b = soft[i + W] * (1 - fx) + soft[i + W + 1] * fx
                        sum += pal[nearest(seen(a * (1 - fy) + b * fy), Q)]
                    }
                    let o = (y * W + x) * 4
                    for j in 0..<3 { out[o + j] = byte(sum[j] / 4) }
                    out[o + 3] = 255
                }
            }
        }
        return out
    }
}
