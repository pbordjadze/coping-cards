import Foundation

/// Which pixels belong to something.
struct Mask {
    var on: [Bool]
    let w: Int
    let h: Int
    init(_ w: Int, _ h: Int) { on = [Bool](repeating: false, count: w * h); self.w = w; self.h = h }
    init(_ p: Plane, _ f: (Float) -> Bool) { on = p.v.map(f); w = p.w; h = p.h }

    private var plane: Plane { Plane(on.map { $0 ? 1 : 0 }, w, h) }
    func grown(_ r: Int) -> Mask { Mask(box(plane, r)) { $0 > 1e-5 } }
    func shrunk(_ r: Int) -> Mask { Mask(box(plane, r)) { $0 > 1 - 1e-5 } }
    func and(_ o: Mask) -> Mask { var m = self; for i in on.indices { m.on[i] = on[i] && o.on[i] }; return m }
    func minus(_ o: Mask) -> Mask { var m = self; for i in on.indices { m.on[i] = on[i] && !o.on[i] }; return m }

    /// With every hole closed over: whatever can't be reached from the edge of the box.
    func plugged(_ b: Box) -> Mask {
        var out = Mask(w, h), stack: [Int] = []
        func open(_ x: Int, _ y: Int) { if !on[y * w + x], !out.on[y * w + x] { out.on[y * w + x] = true; stack.append(y * w + x) } }
        for x in b.x0..<b.x1 { open(x, b.y0); open(x, b.y1 - 1) }
        for y in b.y0..<b.y1 { open(b.x0, y); open(b.x1 - 1, y) }
        while let i = stack.popLast() {
            let x = i % w, y = i / w
            if x > b.x0 { open(x - 1, y) }
            if x < b.x1 - 1 { open(x + 1, y) }
            if y > b.y0 { open(x, y - 1) }
            if y < b.y1 - 1 { open(x, y + 1) }
        }
        var m = Mask(w, h)
        for y in b.y0..<b.y1 { for x in b.x0..<b.x1 { m.on[y * w + x] = !out.on[y * w + x] } }
        return m
    }

    /// Each pixel's distance to the nearest one outside, in pixels (the picture's edge counts as inside).
    func depth() -> [Float] {
        var d = on.map { $0 ? Float(1e6) : 0 }
        let s = Float(2).squareRoot()
        for y in 0..<h {
            for x in 0..<w where on[y * w + x] {
                let i = y * w + x
                if x > 0 { d[i] = min(d[i], d[i - 1] + 1) }
                if y > 0 {
                    d[i] = min(d[i], d[i - w] + 1)
                    if x > 0 { d[i] = min(d[i], d[i - w - 1] + s) }
                    if x < w - 1 { d[i] = min(d[i], d[i - w + 1] + s) }
                }
            }
        }
        for y in stride(from: h - 1, through: 0, by: -1) {
            for x in stride(from: w - 1, through: 0, by: -1) where on[y * w + x] {
                let i = y * w + x
                if x < w - 1 { d[i] = min(d[i], d[i + 1] + 1) }
                if y < h - 1 {
                    d[i] = min(d[i], d[i + w] + 1)
                    if x > 0 { d[i] = min(d[i], d[i + w - 1] + s) }
                    if x < w - 1 { d[i] = min(d[i], d[i + w + 1] + s) }
                }
            }
        }
        return d
    }

    /// Everything that hangs together, largest first.
    func parts(least: Int) -> [Part] {
        var seen = [Bool](repeating: false, count: w * h), out: [Part] = [], stack: [Int] = []
        for start in 0..<(w * h) where on[start] && !seen[start] {
            var px: [Int] = []
            seen[start] = true
            stack.append(start)
            while let i = stack.popLast() {
                px.append(i)
                let x = i % w, y = i / w
                for v in max(0, y - 1)...min(h - 1, y + 1) {
                    for u in max(0, x - 1)...min(w - 1, x + 1) where on[v * w + u] && !seen[v * w + u] {
                        seen[v * w + u] = true
                        stack.append(v * w + u)
                    }
                }
            }
            if px.count >= least { out.append(Part(px, w)) }
        }
        return out.sorted { $0.px.count > $1.px.count }
    }
}

struct Box: Equatable {
    var x0: Int, y0: Int, x1: Int, y1: Int  // x1, y1 just past the end
    var w: Int { x1 - x0 }
    var h: Int { y1 - y0 }
    func with(_ o: Box) -> Box { Box(x0: min(x0, o.x0), y0: min(y0, o.y0), x1: max(x1, o.x1), y1: max(y1, o.y1)) }
    /// The gap between two boxes, 0 when they touch.
    func gap(_ o: Box) -> Double { hypot(Double(max(0, x0 - o.x1, o.x0 - x1)), Double(max(0, y0 - o.y1, o.y0 - y1))) }
}

/// The corners of the smallest outline without dents around some points, in order.
private func hull(_ p: [(Int, Int)]) -> [(Int, Int)] {
    let p = p.sorted { $0 < $1 }
    if p.count < 4 { return p }
    func half(_ s: [(Int, Int)]) -> [(Int, Int)] {
        var o: [(Int, Int)] = []
        for q in s {
            while o.count > 1, (o[o.count - 1].0 - o[o.count - 2].0) * (q.1 - o[o.count - 2].1) <= (o[o.count - 1].1 - o[o.count - 2].1) * (q.0 - o[o.count - 2].0) { o.removeLast() }
            o.append(q)
        }
        return o.dropLast()
    }
    return half(p) + half(p.reversed())
}

/// One connected thing.
struct Part {
    let px: [Int]
    let box: Box
    let cx: Double
    let cy: Double
    init(_ px: [Int], _ w: Int) {
        self.px = px
        var b = Box(x0: .max, y0: .max, x1: 0, y1: 0), sx = 0, sy = 0
        for i in px {
            let x = i % w, y = i / w
            b.x0 = min(b.x0, x); b.y0 = min(b.y0, y); b.x1 = max(b.x1, x + 1); b.y1 = max(b.y1, y + 1)
            sx += x; sy += y
        }
        box = b
        cx = Double(sx) / Double(px.count)
        cy = Double(sy) / Double(px.count)
    }
    /// Everything inside its outline once the dents are filled.
    func filled(_ w: Int) -> [Int] {
        var ends: [Int: (Int, Int)] = [:]
        for i in px { let x = i % w, e = ends[i / w] ?? (x, x); ends[i / w] = (min(e.0, x), max(e.1, x)) }
        let H = hull(ends.flatMap { [($0.value.0, $0.key), ($0.value.1, $0.key)] })
        if H.count < 3 { return px }
        var out: [Int] = []
        for y in box.y0..<box.y1 {
            var a = Double.infinity, b = -Double.infinity
            for (p, q) in zip(H, H.dropFirst() + [H[0]]) where min(p.1, q.1) <= y && max(p.1, q.1) >= y {
                for x in p.1 == q.1 ? [Double(p.0), Double(q.0)] : [Double(p.0) + Double(q.0 - p.0) * Double(y - p.1) / Double(q.1 - p.1)] { a = min(a, x); b = max(b, x) }
            }
            if a <= b { out += (whole(a)...whole(b)).map { y * w + $0 } }
        }
        return out
    }
    var size: Double { Double(max(box.w, box.h)) }
}
