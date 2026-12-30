import Foundation

extension Scan {
    /* Takes a cleaned index card's printed lines off. A ruled line is a run of short marks, all at one
       height, most of the way across; where the pen crosses it the marks are taller, and stay. */
    public static func unruled(_ card: Pixels) -> Pixels {
        let w = card.width, h = card.height, u = Double(max(w, h)) / 1800, ink = Lift.strength(card)
        let marks = Mask(ink) { $0 > 0.05 }
        var out = card
        for down in [false, true] {
            let L = down ? h : w, D = down ? w : h  // along the lines, and across them
            func at(_ s: Int, _ d: Int) -> Int { down ? s * w + d : d * w + s }
            // where each run of marks across the lines is short, its middle
            let most = whole(11 * u), reach = max(2, whole(3 * u))
            var hits = [[(s: Int, a: Int, b: Int)]](repeating: [], count: D)
            for s in 0..<L {
                var d = 0
                while d < D {
                    if !marks.on[at(s, d)] { d += 1; continue }
                    let a = d
                    while d < D, marks.on[at(s, d)] { d += 1 }
                    if d - a <= most { hits[(a + d - 1) / 2].append((s, a, d)) }
                }
            }
            var d = 0
            while d < D {
                func seen(_ m: Int) -> Int { Set((max(0, m - reach)...min(D - 1, m + reach)).flatMap { hits[$0].map(\.s) }).count }
                let quick = (max(0, d - reach)...min(D - 1, d + reach)).reduce(0) { $0 + hits[$1].count }
                guard quick > L * 2 / 5, seen(d) > L * 2 / 5 else { d += 1; continue }
                let best = (d...min(D - 1, d + 2 * reach)).max { seen($0) < seen($1) }!
                // pen that happens to run along the line is darker than the line, and stays
                let near = (max(0, best - reach - 1)...min(D - 1, best + reach + 1)).flatMap { hits[$0] }
                func peak(_ r: (s: Int, a: Int, b: Int)) -> Float { (r.a..<r.b).map { ink.v[at(r.s, $0)] }.max()! }
                let usual = near.map(peak).sorted()[near.count / 2]
                for m in max(0, best - reach - 1)...min(D - 1, best + reach + 1) {
                    for r in hits[m] where peak(r) < usual + 0.22 {
                        for v in max(0, r.a - 1)...min(D - 1, r.b) { let i = at(r.s, v) * 4; for j in 0..<3 { out.data[i + j] = 255 } }
                    }
                }
                d = best + reach * 2 + 1
            }
        }
        return out
    }
}
