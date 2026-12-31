import Foundation

/// A picture being put together. Plain Swift, so what the app will draw can be looked at without a phone.
struct Canvas {
    private(set) var out: Pixels
    var w: Double { Double(out.width) }
    var h: Double { Double(out.height) }

    /// No colour starts it see-through.
    init(_ w: Int, _ h: Int, _ fill: Tint? = nil) {
        out = Pixels(width: w, height: h)
        guard let fill else { return }
        let c = [byte(fill.r), byte(fill.g), byte(fill.b), 255]
        for i in 0..<out.data.count { out.data[i] = c[i & 3] }
    }

    @inline(__always) private mutating func put(_ i: Int, _ c: SIMD4<Float>) {
        if c.w <= 0.002 { return }
        let a0 = Float(out.data[i + 3]) / 255, a = c.w + a0 * (1 - c.w)
        for j in 0..<3 { out.data[i + j] = byte((c[j] * c.w + Float(out.data[i + j]) / 255 * a0 * (1 - c.w)) / a) }
        out.data[i + 3] = byte(a)
    }

    /// A picture centred on a point, turned, at a given width. `tint` draws its shape in one colour.
    mutating func draw(_ p: Pixels, x: Double, y: Double, width: Double, angle: Double = 0, tint: Tint? = nil, round: Double = 0, shadow: Double = 0) {
        let k = Double(p.width) / width, H = Double(p.height) / k, c = cos(angle), s = sin(angle)
        if shadow > 0 { shade(x, y + shadow * 0.5, width, H, angle, round, shadow) }
        let rx = (abs(c) * width + abs(s) * H) / 2 + 1, ry = (abs(s) * width + abs(c) * H) / 2 + 1
        let x0 = max(0, Int(x - rx)), x1 = min(out.width, Int(x + rx) + 1), y0 = max(0, Int(y - ry)), y1 = min(out.height, Int(y + ry) + 1)
        if x0 >= x1 || y0 >= y1 { return }
        let ss = clamp(Int((k * 0.8).rounded(.up)), 2, 5), n = Float(ss * ss)
        for Y in y0..<y1 {
            for X in x0..<x1 {
                var sum = SIMD4<Float>.zero
                for t in 0..<(ss * ss) {
                    let vx = Double(X) + (Double(t % ss) + 0.5) / Double(ss) - x, vy = Double(Y) + (Double(t / ss) + 0.5) / Double(ss) - y
                    let u = vx * c + vy * s + width / 2, v = -vx * s + vy * c + H / 2
                    if u < 0 || v < 0 || u >= width || v >= H { continue }
                    if round > 0 {
                        let a = max(round - u, u - (width - round), 0), b = max(round - v, v - (H - round), 0)
                        if a * a + b * b > round * round { continue }
                    }
                    let q = Lift.sample(p, u * k, v * k)
                    sum += SIMD4(q.x * q.w, q.y * q.w, q.z * q.w, q.w)
                }
                if sum.w <= 0 { continue }
                var q = SIMD4(sum.x / sum.w, sum.y / sum.w, sum.z / sum.w, sum.w / n)
                if let tint { q = SIMD4(tint.r, tint.g, tint.b, q.w) }
                put((Y * out.width + X) * 4, q)
            }
        }
    }

    /// A soft shadow under a rectangle.
    private mutating func shade(_ x: Double, _ y: Double, _ W: Double, _ H: Double, _ angle: Double, _ round: Double, _ blur: Double) {
        let c = cos(angle), s = sin(angle), r = hypot(W, H) / 2 + blur
        for Y in max(0, Int(y - r))..<max(max(0, Int(y - r)), min(out.height, Int(y + r))) {
            for X in max(0, Int(x - r))..<max(max(0, Int(x - r)), min(out.width, Int(x + r))) {
                let vx = Double(X) - x, vy = Double(Y) - y, a = max(0, abs(vx * c + vy * s) - W / 2 + round), b = max(0, abs(vy * c - vx * s) - H / 2 + round)
                let d = hypot(a, b) - round
                if d < blur { put((Y * out.width + X) * 4, SIMD4(0, 0, 0, 0.2 * (1 - smooth(-Float(blur), Float(blur), Float(d))))) }
            }
        }
    }

    /// A length of swatch: repeated sideways, mirrored up and down. `tall` is how high one swatch is drawn.
    mutating func band(_ p: Pixels, x: Double, y: Double, width: Double, height: Double, tall: Double, angle: Double = 0, shift: Double = 0) {
        let k = Double(p.height) / tall, c = cos(angle), s = sin(angle), r = hypot(width, height) / 2, ss = k > 1.3 ? 3 : 2
        let x0 = max(0, Int(x - r)), x1 = min(out.width, Int(x + r) + 1), y0 = max(0, Int(y - r)), y1 = min(out.height, Int(y + r) + 1)
        if x0 >= x1 || y0 >= y1 { return }
        for Y in y0..<y1 {
            for X in x0..<x1 {
                var sum = SIMD4<Float>.zero
                for t in 0..<(ss * ss) {
                    let vx = Double(X) + (Double(t % ss) + 0.5) / Double(ss) - x, vy = Double(Y) + (Double(t / ss) + 0.5) / Double(ss) - y
                    let u = vx * c + vy * s + width / 2, v = -vx * s + vy * c + height / 2
                    if u < 0 || v < 0 || u >= width || v >= height { continue }
                    var a = ((u + shift) * k).truncatingRemainder(dividingBy: Double(p.width))
                    if a < 0 { a += Double(p.width) }
                    var b = (v * k).truncatingRemainder(dividingBy: Double(p.height) * 2)
                    if b >= Double(p.height) { b = Double(p.height) * 2 - b }
                    let q = Lift.sample(p, a, b)
                    sum += SIMD4(q.x, q.y, q.z, 1)
                }
                if sum.w <= 0 { continue }
                put((Y * out.width + X) * 4, SIMD4(sum.x / sum.w, sum.y / sum.w, sum.z / sum.w, sum.w / Float(ss * ss)))
            }
        }
    }

    /// The picture blown up to cover everything, and blurred; paler the lower its `strength`.
    mutating func wash(_ p: Pixels, strength: Double = 1) {
        let s = 90, W = s, H = max(8, Int(Double(s) * h / w)), k = max(Double(W) / Double(p.width), Double(H) / Double(p.height))
        var small = Canvas(W, H, Tint(1, 1, 1))
        small.draw(p, x: Double(W) / 2, y: Double(H) / 2, width: Double(p.width) * k)
        var b = Pixels(width: W, height: H)
        let P = (0..<3).map { j in box(box(box(Plane((0..<W * H).map { Float(small.out.data[$0 * 4 + j]) / 255 }, W, H), 7), 7), 7) }
        for i in 0..<W * H { for j in 0..<3 { b.data[i * 4 + j] = byte(P[j].v[i]) }; b.data[i * 4 + 3] = byte(Float(strength)) }
        draw(b, x: w / 2, y: h / 2, width: w * 1.04)
    }
}
