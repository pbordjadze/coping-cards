import Foundation

/// How a phone is dressed from one card.
public struct Style: Sendable, Equatable, Codable {
    public enum Layout: String, CaseIterable, Sendable, Codable {
        /// The card's own parts, laid out again for a tall screen.
        case pieces
        /// Its parts scattered small all over.
        case scattered
        /// The card itself, whole.
        case whole
    }
    public var layout: Layout
    public var back: Tint
    /// Whole to begin with: taped-over lettering can't be lifted in one piece, and the card itself is always right.
    public init(layout: Layout = .whole, back: Tint = Tint(1, 1, 1)) { self.layout = layout; self.back = back }
}

public enum WidgetShape: String, CaseIterable, Sendable, Codable {
    case small, medium, large
    /// Width over height, near enough to every iPhone's.
    public var ratio: Double { switch self { case .small: 1; case .medium: 2.13; case .large: 0.954 } }
    var width: Int { self == .small ? 520 : 1050 }
}

public enum WidgetFace: String, CaseIterable, Sendable, Codable { case card, words, sticker, pattern }

/// A card, taken apart and ready to dress a phone.
public struct Kit: Sendable {
    public let card: Pixels
    /// Everything that was lifted, and which of it is used.
    public let lifted: Pieces
    public let pieces: Pieces

    /// `leaving` names pieces not to use, by their place in `lifted.all`.
    public init(card: Pixels, leaving: Set<Int> = []) { self.init(card: card, lifted: Lift.pieces(card), leaving: leaving) }

    private init(card: Pixels, lifted: Pieces, leaving: Set<Int>) {
        self.card = card
        self.lifted = lifted
        pieces = Pieces(all: lifted.all.enumerated().filter { !leaving.contains($0.offset) }.map(\.element), colours: lifted.colours)
    }

    /// The same card without some of its pieces; quick, since nothing is lifted again.
    public func without(_ leaving: Set<Int>) -> Kit { Kit(card: card, lifted: lifted, leaving: leaving) }

    var textures: [Piece] { pieces.of(.texture).sorted { size($0) > size($1) } }
    private var strips: [Piece] { pieces.of(.row).filter { solid($0) } }
    private var beads: [Piece] { pieces.of(.row).filter { !solid($0) } }
    private var stickers: [Piece] { pieces.of(.sticker).filter { size($0) > 0.002 }.sorted { size($0) > size($1) } }
    /// Lettering worth showing by itself; stray strokes are left out.
    private var words: [Piece] {
        let all = pieces.of(.ink), most = all.map { $0.width * $0.height }.max() ?? 0
        return all.filter { $0.width * $0.height > most * 0.15 && $0.width > 0.09 && $0.image.width > $0.image.height }
    }
    private func size(_ p: Piece) -> Double { Double(p.image.width * p.image.height) / Double(card.width * card.height) }
    private func solid(_ p: Piece) -> Bool { stride(from: 3, to: p.image.data.count, by: 4 * 97).allSatisfy { p.image.data[$0] == 255 } }

    /// Whether there is anything to lay out; a card painted edge to edge is only ever shown whole.
    public var hasPieces: Bool { !pieces.all.isEmpty }

    /// Backgrounds that suit the card: papers, then its own colours, pale and full.
    public var backs: [Tint] {
        func pale(_ c: Tint) -> Tint { Tint(1 - (1 - c.r) * 0.2, 1 - (1 - c.g) * 0.2, 1 - (1 - c.b) * 0.2) }
        let own = Array(pieces.colours.prefix(3))
        return [Tint(1, 1, 1), Tint(0.99, 0.965, 0.91)] + own.map(pale) + own
    }

    private func ink(on back: Tint) -> Tint? { back.light < 0.5 ? Tint(1, 1, 1) : nil }

    // MARK: Screens

    public func lockScreen(_ s: Style, width: Int, height: Int) -> Pixels {
        if s.layout == .whole || !hasPieces { return whole(s, width, height, centre: 0.6) }
        if s.layout == .scattered { return scattered(s, width, height) }
        var c = Canvas(width, height, s.back)
        let w = c.w, h = c.h
        if let t = textures.first {
            c.band(t.image, x: w / 2, y: h * 0.042, width: w * 1.1, height: h * 0.055, tall: h * 0.055, angle: 0.012)
            c.band(t.image, x: w / 2, y: h * 0.82, width: w * 1.1, height: h * 0.068, tall: h * 0.068, angle: -0.014, shift: w * 0.3)
        }
        let list = stack
        let art = Array(stickers.prefix(list.isEmpty ? 5 : 4))
        // the clock and its widgets keep the top third
        let top = 0.38, foot = textures.isEmpty ? 0.88 : 0.77
        if list.isEmpty {
            place(&c, art, [(0.5, 0.55, 0.62), (0.24, 0.76, 0.34), (0.77, 0.78, 0.32), (0.18, 0.4, 0.2), (0.83, 0.39, 0.2)])
        } else {
            let room = art.isEmpty ? foot : top + (foot - top) * 0.66
            pile(&c, list, x: w / 2, y: h * (top + room) / 2, width: w * 0.84, height: h * (room - top) * 0.94, tint: ink(on: s.back))
            place(&c, art, [(0.25, foot - 0.075, 0.36), (0.74, foot - 0.07, 0.36), (0.5, 0.93, 0.26), (0.86, foot - 0.17, 0.16)])
        }
        if let r = strips.first {
            // laid across the corner the way it lay on the card
            let a = abs(r.angle) < 0.2 ? r.angle : clamp(r.angle, -1.25, 1.25)
            c.draw(r.image, x: w * 0.8, y: h * 0.79, width: w * 0.95, angle: a, shadow: w * 0.006)
        }
        return c.out
    }

    public func homeScreen(_ s: Style, width: Int, height: Int) -> Pixels {
        if s.layout == .whole || !hasPieces { return whole(s, width, height, centre: 0.5) }
        if s.layout == .scattered || (textures.isEmpty && strips.isEmpty && beads.isEmpty) { return scattered(s, width, height) }
        var c = Canvas(width, height, s.back)
        let w = c.w, h = c.h
        if let t = textures.first {
            c.band(t.image, x: w / 2, y: h * 0.03, width: w * 1.02, height: h * 0.061, tall: h * 0.061)
            c.band(t.image, x: w / 2, y: h * 0.935, width: w * 1.02, height: h * 0.131, tall: h * 0.07)
        }
        let edge = textures.isEmpty ? 0.985 : 0.868
        if let r = strips.first {
            let H = h * 0.02, one = H * Double(r.image.width) / Double(r.image.height)
            c.band(r.image, x: w / 2, y: h * edge, width: max(w, one), height: H, tall: H)
        } else if let r = beads.first {
            c.draw(r.image, x: w / 2, y: h * (edge - 0.012), width: w * 0.9)
        }
        return c.out
    }

    /// The card whole, on its own colours let run together.
    private func whole(_ s: Style, _ width: Int, _ height: Int, centre: Double) -> Pixels {
        var c = Canvas(width, height, s.back)
        // on white, a breath of its own colours, so white paper has something to lie on
        if !hasPieces { c.wash(card) } else if s.back == Tint(1, 1, 1) { c.wash(card, strength: 0.55) }
        let W = c.w * 0.9, H = min(W * Double(card.height) / Double(card.width), c.h * 0.5)
        c.draw(card, x: c.w / 2, y: c.h * centre, width: H * Double(card.width) / Double(card.height), round: c.w * 0.025, shadow: c.w * 0.03)
        return c.out
    }

    private func scattered(_ s: Style, _ width: Int, _ height: Int) -> Pixels {
        var c = Canvas(width, height, s.back)
        let w = c.w, h = c.h
        var set = Array(stickers.prefix(5)).map { ($0, 0.21) }
        set += beads.prefix(1).map { ($0, 0.3) } + strips.prefix(1).map { ($0, 0.42) } + words.prefix(set.isEmpty ? 3 : 1).map { ($0, 0.32) }
        if set.isEmpty { set = textures.prefix(2).map { ($0, 0.25) } }
        if set.isEmpty { return whole(s, width, height, centre: 0.5) }
        let rows = max(5, Int((h / w * 3.4).rounded()))
        for r in 0..<rows {
            for k in 0..<3 {
                let n = r * 3 + k, (p, size) = set[(n + r) % set.count], odd = r % 2 == 1
                let wide = w * size * (Double(p.image.height) > Double(p.image.width) * 0.9 ? 0.75 : 1)
                // the same small turns every time, so the picture is the same when it is made again
                let turn = sin(Double(n) * 2.4) * 0.28
                c.draw(p.image, x: w * ((Double(k) + (odd ? 0.5 : 0)) / 2.5 + 0.1), y: h * (Double(r) + 0.5) / Double(rows), width: wide, angle: turn, tint: p.kind == .ink ? ink(on: s.back) : nil)
            }
        }
        return c.out
    }

    // MARK: Widgets

    /// The faces this card can make.
    public var faces: [WidgetFace] {
        [.card] + (stack.isEmpty ? [] : [.words]) + (stickers.isEmpty ? [] : [.sticker]) + (textures.isEmpty ? [] : [.pattern])
    }

    public func widget(_ face: WidgetFace, _ shape: WidgetShape, _ s: Style) -> Pixels {
        let W = shape.width, H = Int(Double(W) / shape.ratio)
        var c = Canvas(W, H, s.back)
        let w = c.w, h = c.h, t = textures.first
        switch face {
        case .card:
            let r = Double(card.width) / Double(card.height)
            if max(r / shape.ratio, shape.ratio / r) < 1.15 {  // near enough the same shape to fill it
                c.draw(card, x: w / 2, y: h / 2, width: max(w, h * r))
            } else {
                // white stands for the card's own colours, as it does on a wallpaper; any other is as it was chosen
                if let t, s.back == Tint(1, 1, 1) { c.band(t.image, x: w / 2, y: h / 2, width: w, height: h, tall: max(w, h) * 0.24) } else if !hasPieces { c.wash(card) } else if s.back == Tint(1, 1, 1) { c.wash(card, strength: 0.55) }
                c.draw(card, x: w / 2, y: h / 2, width: min(w * 0.88, h * 0.88 * r), round: w * 0.02, shadow: w * 0.02)
            }
        case .words:
            var a = 0.08, b = 0.92
            if let t {
                let d = shape == .medium ? 0.17 : 0.2
                c.band(t.image, x: w / 2, y: h * d / 2, width: w, height: h * d, tall: h * d)
                c.band(t.image, x: w / 2, y: h * (1 - d / 2), width: w, height: h * d, tall: h * d, shift: w * 0.4)
                a = d + 0.04; b = 1 - d - 0.04
            }
            pile(&c, stack, x: w / 2, y: h * (a + b) / 2, width: w * 0.86, height: h * (b - a), tint: ink(on: s.back))
        case .sticker:
            let art = Array(stickers.prefix(shape == .small ? 1 : 3))
            if art.count < 2 { place(&c, art, [(0.5, 0.5, 0.8)], tallest: 0.8) } else if shape == .medium {
                place(&c, art, art.count == 2 ? [(0.28, 0.5, 0.42), (0.74, 0.5, 0.4)] : [(0.2, 0.5, 0.31), (0.52, 0.5, 0.27), (0.82, 0.5, 0.27)], tallest: 0.8)
            } else { place(&c, art, [(0.5, 0.33, 0.7), (0.29, 0.77, 0.42), (0.74, 0.76, 0.38)], tallest: 0.5) }
        case .pattern:
            if let t { c.band(t.image, x: w / 2, y: h / 2, width: w, height: h, tall: h * (shape == .large ? 0.25 : 0.5)) }
            if let r = strips.first { c.band(r.image, x: w / 2, y: h / 2, width: w, height: h * 0.13, tall: h * 0.13) } else if let r = beads.first { c.draw(r.image, x: w / 2, y: h / 2, width: w * 0.86) }
        }
        return c.out
    }

    /// For the Lock Screen, where iOS keeps only the shape and gives it the clock's colour.
    /// The whole card, solid where it is dark: a few words of it by themselves can say the wrong thing.
    public func lockWidget() -> Pixels {
        let k = 420 / Double(max(card.width, card.height)), w = Int(Double(card.width) * k), h = Int(Double(card.height) * k)
        let p = shrink(card, w, h)
        var out = Pixels(width: w, height: h)
        for i in 0..<w * h {
            for j in 0..<3 { out.data[i * 4 + j] = 255 }
            out.data[i * 4 + 3] = byte(smooth(0.04, 0.6, 1 - luma(p[0].v[i], p[1].v[i], p[2].v[i])))
        }
        return out
    }

    // MARK: Handouts

    /// A trim for the top of a page, clear where there is nothing; nil when the card has no rows or patterns.
    public func trim(width: Int) -> Pixels? {
        let w = Double(width)
        if let t = textures.first {
            var c = Canvas(width, Int(w * 0.075))
            c.band(t.image, x: w / 2, y: c.h / 2, width: w, height: c.h, tall: c.h)
            return c.out
        }
        if let r = strips.first {
            var c = Canvas(width, Int(w * 0.035))
            c.band(r.image, x: w / 2, y: c.h / 2, width: w, height: c.h, tall: c.h)
            return c.out
        }
        guard let r = beads.first else { return nil }
        let tall = w * Double(r.image.height) / Double(r.image.width)
        var c = Canvas(width, Int(min(tall, w * 0.09).rounded(.up)))
        c.draw(r.image, x: w / 2, y: c.h / 2, width: w * min(1, c.h / tall))
        return c.out
    }

    /// The card's strongest colour, dark enough to read as lettering on white (WCAG's 4.5 to 1).
    public var accent: Tint? {
        func strength(_ c: Tint) -> Float { max(c.r, c.g, c.b) - min(c.r, c.g, c.b) }
        func linear(_ v: Float) -> Float { v <= 0.04045 ? v / 12.92 : powf((v + 0.055) / 1.055, 2.4) }
        guard var c = lifted.colours.max(by: { strength($0) < strength($1) }), strength(c) > 0.15 else { return nil }
        while 1.05 / (0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b) + 0.05) < 4.6 { c = Tint(c.r * 0.96, c.g * 0.96, c.b * 0.96) }
        return c
    }

    // MARK: Laying out

    /// Lettering and beads in the order they come on the card.
    private var stack: [Piece] {
        let w = words
        if w.isEmpty { return [] }
        let most = w.sorted { $0.width * $0.height > $1.width * $1.height }.prefix(5).map(\.y)
        return (w.filter { most.contains($0.y) } + beads.filter { $0.width > 0.25 }).sorted { $0.y + $0.height / 2 < $1.y + $1.height / 2 }
    }

    /// One above the other at one scale, so the lettering keeps the sizes it was drawn at.
    private func pile(_ c: inout Canvas, _ list: [Piece], x: Double, y: Double, width: Double, height: Double, tint: Tint?) {
        if list.isEmpty { return }
        let wide = Double(list.map(\.image.width).max()!), gap = Double(list.map(\.image.height).max()!) * 0.22
        let tall = list.reduce(0) { $0 + Double($1.image.height) } + gap * Double(list.count - 1), k = min(width / wide, height / tall)
        var at = y - tall * k / 2
        for p in list {
            let H = Double(p.image.height) * k
            c.draw(p.image, x: x, y: at + H / 2, width: Double(p.image.width) * k, tint: p.kind == .ink || c.out.data[3] == 0 ? tint : nil)
            at += H + gap * k
        }
    }

    /// Each into its own spot: middle x and y, and the most width, all as shares of the canvas.
    private func place(_ c: inout Canvas, _ art: [Piece], _ spots: [(Double, Double, Double)], tallest: Double = 1) {
        for (p, s) in zip(art, spots) {
            let r = Double(p.image.width) / Double(p.image.height), most = min(c.w * s.2, min(c.w * s.2 * 1.05, c.h * tallest) * r)
            c.draw(p.image, x: c.w * s.0, y: c.h * s.1, width: most)
        }
    }
}
