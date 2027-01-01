import SwiftUI

/// The craft table: washi tape, a stick-on gem and a card set down a little crooked. The patterns are drawn here, one of the
/// app's own night and three in the spirit of the tapes on the first cards it was made for.
enum Craft {
    static let blue = Color(red: 0.07, green: 0.22, blue: 0.58)
    /// The app's own colour, on a page: paper is white by night too, so it never changes.
    static let plum = Color(red: 0.482, green: 0.247, blue: 0.494)
    static let berry = Color(red: 0.64, green: 0.08, blue: 0.29)
    static let gold = Color(red: 0.93, green: 0.74, blue: 0.36)
    static let lime = Color(red: 0.68, green: 0.75, blue: 0.20)
    static let teal = Color(red: 0.10, green: 0.42, blue: 0.47)

    /// The same number for the same thing every time, so a tape or a tilt stays as it was.
    static func number(_ id: UUID) -> Int { Int(id.uuid.0) * 7 + Int(id.uuid.15) }
}

/// A torn piece of washi tape.
struct Tape: View {
    enum Pattern: String, Codable, CaseIterable {
        case waves, lattice, suns, moonlight
        /// A tape from a newer app than this is shown as the usual one, and its page still opens.
        init(from decoder: Decoder) throws { self = Self(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .moonlight }
        /// The colour of words beside it.
        var ink: Color { switch self { case .waves: Craft.blue; case .lattice: Craft.berry; case .suns: Craft.teal; case .moonlight: Craft.plum } }
        var name: String { switch self { case .waves: "Blue tape"; case .lattice: "Berry tape"; case .suns: "Green tape"; case .moonlight: "Moonlit tape" } }
    }
    var pattern: Pattern
    var seed = 0

    init(_ pattern: Pattern, seed: Int = 0) { self.pattern = pattern; self.seed = seed }
    init(for id: UUID) { let n = Craft.number(id); self.init(Pattern.allCases[n % Pattern.allCases.count], seed: n) }

    var body: some View {
        Canvas { c, size in
            c.clip(to: torn(size))
            let all = CGRect(origin: .zero, size: size), h = size.height
            switch pattern {
            case .waves:
                c.fill(Path(all), with: .color(Craft.blue))
                let r = h * 0.32
                for row in 0..<4 {
                    for i in -1...Int(size.width / (2 * r)) + 1 {
                        let x = (CGFloat(i) * 2 + (row % 2 == 0 ? 0 : 1)) * r, y = CGFloat(row) * r * 1.05
                        for k: CGFloat in [1, 0.62] { c.stroke(Path { $0.addArc(center: CGPoint(x: x, y: y), radius: r * k, startAngle: .zero, endAngle: .degrees(180), clockwise: false) }, with: .color(.white.opacity(k == 1 ? 0.95 : 0.55)), lineWidth: h * 0.045) }
                    }
                }
            case .lattice:
                c.fill(Path(all), with: .color(Craft.berry))
                let s = h / 2
                for row in 0...2 {
                    for i in 0...Int(size.width / s) + 1 {
                        let x = CGFloat(i) * s, y = CGFloat(row) * s, d = s * 0.46
                        let petals = [CGPoint(x: x + s * 0.27, y: y), CGPoint(x: x - s * 0.27, y: y), CGPoint(x: x, y: y + s * 0.27), CGPoint(x: x, y: y - s * 0.27)]
                        for p in petals { c.stroke(Path(ellipseIn: CGRect(x: p.x - d / 2, y: p.y - d / 2, width: d, height: d)), with: .color(Craft.gold), lineWidth: h * 0.035) }
                    }
                }
            case .suns:
                c.fill(Path(all), with: .color(Craft.lime))
                let step = h * 1.1
                for i in 0...Int(size.width / step) + 1 {
                    let at = CGPoint(x: (CGFloat(i) + 0.3) * step, y: h / 2)
                    func dot(_ p: CGPoint, _ r: CGFloat, _ color: Color) { c.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)), with: .color(color)) }
                    dot(at, h * 0.24, Craft.teal)
                    dot(at, h * 0.11, Color(red: 0.35, green: 0.68, blue: 0.72))
                    for k in 0..<12 { let a = CGFloat(k) * .pi / 6; dot(CGPoint(x: at.x + cos(a) * h * 0.37, y: at.y + sin(a) * h * 0.37), h * 0.035, Craft.teal) }
                }
            case .moonlight:
                c.fill(Path(all), with: .color(Theme.midnight))
                // a moon, then two stars, and again
                let step = h * 2.1
                func star(_ x: CGFloat, _ y: CGFloat, _ d: CGFloat) { c.fill(Sparkle().path(in: CGRect(x: x - d / 2, y: y - d / 2, width: d, height: d)), with: .color(Theme.goldLight)) }
                for i in 0...Int(size.width / step) + 1 {
                    let x = (CGFloat(i) + 0.3) * step, d = h * 0.56
                    c.fill(Crescent.path(in: CGRect(x: x - d / 2, y: (h - d) / 2, width: d, height: d)), with: .color(Theme.goldLight))
                    star(x + h * 0.86, h * 0.34, h * 0.44)
                    star(x + h * 1.3, h * 0.7, h * 0.28)
                }
            }
        }
        .opacity(0.94)
        .shadow(color: .black.opacity(0.18), radius: 1.5, y: 1)
        .accessibilityHidden(true)
    }

    /// Straight along its length, torn at both ends.
    private func torn(_ s: CGSize) -> Path {
        let n = 9, deep = min(s.height * 0.16, 5)
        func bite(_ i: Int, _ end: Int) -> CGFloat { CGFloat(abs((seed &* 31 &+ i &* 47 &+ end &* 19) % 10)) / 10 * deep }
        return Path { p in
            p.move(to: CGPoint(x: bite(0, 0), y: 0))
            for i in 0...n { p.addLine(to: CGPoint(x: s.width - bite(i, 1), y: s.height * CGFloat(i) / CGFloat(n))) }
            for i in (0...n).reversed() { p.addLine(to: CGPoint(x: bite(i, 0), y: s.height * CGFloat(i) / CGFloat(n))) }
            p.closeSubpath()
        }
    }
}

/// A box framed in tape, for breathing around: up, across, down and back.
struct BreathBox: View {
    var tape: CGFloat

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            Tape(.moonlight, seed: 3).frame(width: w + tape, height: tape).position(x: w / 2, y: 0)
            Tape(.moonlight, seed: 8).frame(width: w + tape, height: tape).position(x: w / 2, y: h)
            Tape(.moonlight, seed: 5).frame(width: h + tape, height: tape).rotationEffect(.degrees(90)).position(x: 0, y: h / 2)
            Tape(.moonlight, seed: 1).frame(width: h + tape, height: tape).rotationEffect(.degrees(90)).position(x: w, y: h / 2)
        }
    }

    /// Where side `i` begins: the bottom left first.
    static func corner(_ i: Int, in s: CGSize, inset: CGFloat = 0) -> CGPoint {
        let n = i % 4
        return CGPoint(x: n < 2 ? inset : s.width - inset, y: n == 0 || n == 3 ? s.height - inset : inset)
    }
}

/// A stick-on gem: what marks a favorite.
struct Gem: View {
    var body: some View {
        Canvas { c, s in
            let r = min(s.width, s.height) / 2, at = CGPoint(x: s.width / 2, y: s.height / 2)
            func spot(_ k: CGFloat, _ a: CGFloat) -> CGPoint { CGPoint(x: at.x + cos(a) * r * k, y: at.y + sin(a) * r * k) }
            c.fill(Path(ellipseIn: CGRect(x: at.x - r, y: at.y - r, width: 2 * r, height: 2 * r)), with: .color(Color(red: 0.03, green: 0.16, blue: 0.55)))
            for i in 0..<8 {
                let a = CGFloat(i) * .pi / 4 + 0.2, light = Double(0.5 + 0.5 * cos(a + 2.2))
                c.fill(Path { p in p.move(to: spot(0.58, a)); p.addLine(to: spot(0.95, a + 0.05)); p.addLine(to: spot(0.95, a + .pi / 4 - 0.05)); p.addLine(to: spot(0.58, a + .pi / 4)); p.closeSubpath() },
                       with: .color(Color(red: 0.05 + 0.3 * light, green: 0.25 + 0.4 * light, blue: 0.75 + 0.25 * light)))
            }
            c.fill(Path { p in for i in 0..<8 { let q = spot(0.55, CGFloat(i) * .pi / 4 + 0.2); if i == 0 { p.move(to: q) } else { p.addLine(to: q) } }; p.closeSubpath() },
                   with: .linearGradient(Gradient(colors: [Color(red: 0.35, green: 0.62, blue: 1), Color(red: 0.05, green: 0.25, blue: 0.8)]), startPoint: spot(0.6, -2.2), endPoint: spot(0.6, 0.9)))
            c.fill(Path(ellipseIn: CGRect(x: at.x - r * 0.42, y: at.y - r * 0.48, width: r * 0.3, height: r * 0.2)), with: .color(.white.opacity(0.9)))
        }
        .accessibilityHidden(true)
    }
}

/// A picture taped down, a little crooked, the same way each time.
struct Taped: ViewModifier {
    var id: UUID
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var down: Bool
    init(id: UUID) { self.id = id; _down = State(initialValue: Self.settled.contains(id)) }
    /// Each one settles once a launch, not every time it scrolls back in.
    @MainActor private static var settled: Set<UUID> = []

    func body(content: Content) -> some View {
        let n = Craft.number(id), tilt = Double(n % 7 - 3) * 0.55
        content
            .overlay(alignment: .top) { Tape(for: id).frame(width: 50, height: 15).rotationEffect(.degrees(Double(n % 5 - 2) * 2.5)).offset(y: -11) }
            .rotationEffect(.degrees(down || still ? tilt : tilt * 3))
            .onAppear { guard Self.settled.insert(id).inserted else { return }; withAnimation(still ? nil : .spring(response: 0.45, dampingFraction: 0.6)) { down = true } }
    }
}
