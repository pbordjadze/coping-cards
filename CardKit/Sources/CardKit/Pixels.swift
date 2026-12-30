import Foundation

/// A picture as plain bytes: red, green, blue, alpha (not premultiplied), rows from the top.
public struct Pixels: Sendable {
    public var data: [UInt8]
    public let width: Int
    public let height: Int

    public init(data: [UInt8], width: Int, height: Int) {
        precondition(data.count == width * height * 4)
        self.data = data
        self.width = width
        self.height = height
    }

    public init(width: Int, height: Int) {
        self.init(data: [UInt8](repeating: 0, count: width * height * 4), width: width, height: height)
    }

    /// Turned clockwise by quarters.
    public func turned(_ quarters: Int) -> Pixels {
        let q = ((quarters % 4) + 4) % 4
        if q == 0 { return self }
        var out = q == 2 ? Pixels(width: width, height: height) : Pixels(width: height, height: width)
        for y in 0..<out.height {
            for x in 0..<out.width {
                let (u, v) = q == 1 ? (y, height - 1 - x) : q == 2 ? (width - 1 - x, height - 1 - y) : (width - 1 - y, x)
                let i = (v * width + u) * 4, o = (y * out.width + x) * 4
                for j in 0..<4 { out.data[o + j] = data[i + j] }
            }
        }
        return out
    }
}

public struct Point: Sendable, Equatable, Codable {
    public var x: Double
    public var y: Double
    public init(_ x: Double, _ y: Double) { self.x = x; self.y = y }
}

/// One colour, 0...1 a channel.
public struct Tint: Sendable, Equatable, Codable {
    public var r: Float
    public var g: Float
    public var b: Float
    public init(_ r: Float, _ g: Float, _ b: Float) { self.r = r; self.g = g; self.b = b }
    public var light: Float { luma(r, g, b) }
}

/// One channel, 0...1.
struct Plane {
    var v: [Float]
    let w: Int
    let h: Int
    init(_ v: [Float], _ w: Int, _ h: Int) { self.v = v; self.w = w; self.h = h }
    init(_ w: Int, _ h: Int, fill: Float = 0) { self.init([Float](repeating: fill, count: w * h), w, h) }
    func map(_ f: (Float) -> Float) -> Plane { Plane(v.map(f), w, h) }
}

@inline(__always) func luma(_ r: Float, _ g: Float, _ b: Float) -> Float { 0.299 * r + 0.587 * g + 0.114 * b }
@inline(__always) func clamp<T: Comparable>(_ v: T, _ a: T, _ b: T) -> T { v < a ? a : v > b ? b : v }
@inline(__always) func smooth(_ a: Float, _ b: Float, _ v: Float) -> Float {
    let t = clamp((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)
}
@inline(__always) func whole(_ v: Double) -> Int { Int((v + 0.5).rounded(.down)) }
@inline(__always) func whole(_ v: Float) -> Int { Int((v + 0.5).rounded(.down)) }
@inline(__always) func byte(_ v: Float) -> UInt8 { UInt8(clamp(v, 0, 1) * 255 + 0.5) }

/// Area average down to w × h: three planes.
func shrink(_ img: Pixels, _ w: Int, _ h: Int) -> [Plane] {
    var out = [Plane(w, h), Plane(w, h), Plane(w, h)]
    let W = img.width, H = img.height
    img.data.withUnsafeBufferPointer { data in
        for y in 0..<h {
            let y0 = y * H / h, y1 = max(y0 + 1, (y + 1) * H / h)
            for x in 0..<w {
                let x0 = x * W / w, x1 = max(x0 + 1, (x + 1) * W / w)
                var r = 0, g = 0, b = 0
                for v in y0..<y1 {
                    var i = (v * W + x0) * 4
                    for _ in x0..<x1 {
                        r += Int(data[i]); g += Int(data[i + 1]); b += Int(data[i + 2])
                        i += 4
                    }
                }
                let n = Float((y1 - y0) * (x1 - x0) * 255), k = y * w + x
                out[0].v[k] = Float(r) / n; out[1].v[k] = Float(g) / n; out[2].v[k] = Float(b) / n
            }
        }
    }
    return out
}

/// Mean over a (2r+1) box, edges clipped.
func box(_ p: Plane, _ r: Int) -> Plane {
    let w = p.w, h = p.h
    guard r > 0 else { return p }
    var t = [Float](repeating: 0, count: w * h), o = t
    p.v.withUnsafeBufferPointer { p in
        t.withUnsafeMutableBufferPointer { t in
            for y in 0..<h {
                var s: Double = 0, n: Double = 0
                let q = y * w
                for x in 0..<min(r, w) { s += Double(p[q + x]); n += 1 }
                for x in 0..<w {
                    if x + r < w { s += Double(p[q + x + r]); n += 1 }
                    if x - r - 1 >= 0 { s -= Double(p[q + x - r - 1]); n -= 1 }
                    t[q + x] = Float(s / n)
                }
            }
        }
    }
    // down the columns a whole row at a time, which is kinder to memory than one column at a time
    var s = [Double](repeating: 0, count: w), n: Double = 0
    t.withUnsafeBufferPointer { t in
        o.withUnsafeMutableBufferPointer { o in
            s.withUnsafeMutableBufferPointer { s in
                for y in 0..<min(r, h) { for x in 0..<w { s[x] += Double(t[y * w + x]) }; n += 1 }
                for y in 0..<h {
                    if y + r < h { let q = (y + r) * w; for x in 0..<w { s[x] += Double(t[q + x]) }; n += 1 }
                    if y - r - 1 >= 0 { let q = (y - r - 1) * w; for x in 0..<w { s[x] -= Double(t[q + x]) }; n -= 1 }
                    let q = y * w
                    for x in 0..<w { o[q + x] = Float(s[x] / n) }
                }
            }
        }
    }
    return Plane(o, w, h)
}
