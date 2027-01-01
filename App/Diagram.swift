import SwiftUI

/// A diagram with places to type in, or to leave empty and write in by hand. Everything is laid out in widths: a diagram
/// is 1 wide, and `height` tall.
enum Diagram: String, Codable, CaseIterable, Identifiable {
    case venn = "Venn diagram", three = "Three-circle Venn", cycle = "Cycle", web = "Web", rings = "Circles within circles"
    case squares = "Four squares", steps = "Steps", pyramid = "Pyramid", gauge = "Thermometer"

    var id: String { rawValue }

    /// How many parts it may have; the others are always the same.
    var parts: ClosedRange<Int>? {
        switch self { case .venn, .three, .squares: nil; case .cycle, .steps: 3...6; case .web: 3...8; case .rings: 2...4; case .pyramid, .gauge: 3...5 }
    }
    var start: Int { switch self { case .venn: 2; case .three, .cycle, .rings: 3; case .web: 5; default: 4 } }
    func count(_ n: Int) -> Int { parts.map { min(max(n, $0.lowerBound), $0.upperBound) } ?? start }

    /// A place for words.
    struct Slot: Equatable { var box: CGRect; var hint: String; var bold = false; var leading = false }

    func height(_ n: Int) -> CGFloat {
        switch self {
        case .venn: 0.72
        case .three: 0.84
        case .cycle, .web: 0.82
        case .rings: 0.86
        case .squares: 0.76
        case .steps: CGFloat(n) * 0.17 - 0.05
        case .pyramid: 0.74
        case .gauge: CGFloat(n) * 0.15 + 0.2
        }
    }

    func slots(_ n: Int) -> [Slot] {
        func mid(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ hint: String = "", bold: Bool = false) -> Slot { Slot(box: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h), hint: hint, bold: bold) }
        switch self {
        case .venn:
            return [mid(0.28, 0.045, 0.4, 0.08, "One side", bold: true), mid(0.72, 0.045, 0.4, 0.08, "The other", bold: true),
                    mid(0.205, 0.41, 0.27, 0.3, "Only here"), mid(0.5, 0.41, 0.2, 0.3, "Both"), mid(0.795, 0.41, 0.27, 0.3, "Only here")]
        case .three:
            return [mid(0.235, 0.24, 0.23, 0.17, "One", bold: true), mid(0.765, 0.24, 0.23, 0.17, "Two", bold: true), mid(0.5, 0.72, 0.25, 0.14, "Three", bold: true),
                    mid(0.5, 0.17, 0.15, 0.13), mid(0.355, 0.475, 0.13, 0.11), mid(0.645, 0.475, 0.13, 0.11), mid(0.5, 0.375, 0.15, 0.13, "All")]
        case .cycle: return nodes(n).enumerated().map { Slot(box: $1.insetBy(dx: 0.015, dy: 0.01), hint: "Step \($0 + 1)", bold: true) }
        case .web: return [Slot(box: Self.hub.insetBy(dx: 0.03, dy: 0.025), hint: "Middle", bold: true)] + nodes(n).map { Slot(box: $0.insetBy(dx: 0.03, dy: 0.02), hint: "Idea") }
        case .rings:
            // the innermost first; each other ring's words sit in the top of its band
            return (0..<n).map { (i: Int) -> Slot in
                let r = Self.ring(i, of: n), c = Self.centre(i, of: n)
                if i == 0 { return mid(0.5, c, r * 1.5, r * 1.1, "Inside", bold: true) }
                let top = c - r, below = Self.centre(i - 1, of: n) - Self.ring(i - 1, of: n)
                return mid(0.5, (top + below) / 2 + 0.008, r * 1.05, (below - top) * 0.72, i == n - 1 ? "Outside" : "Between", bold: true)
            }
        case .squares:
            func cell(_ i: Int, _ top: CGFloat, _ tall: CGFloat) -> CGRect { CGRect(x: i % 2 == 0 ? 0.02 : 0.52, y: (i < 2 ? 0 : 0.38) + top, width: 0.46, height: tall) }
            let heads = (0..<4).map { (i: Int) -> Slot in Slot(box: cell(i, 0.008, 0.075), hint: "Heading", bold: true, leading: true) }
            return heads + (0..<4).map { (i: Int) -> Slot in Slot(box: cell(i, 0.1, 0.265), hint: "", leading: true) }
        case .steps: return nodes(n).enumerated().map { Slot(box: $1.insetBy(dx: 0.03, dy: 0.012), hint: "Step \($0 + 1)") }
        case .pyramid:
            let tall: CGFloat = height(n) / CGFloat(n)
            return (0..<n).map { (i: Int) -> Slot in
                let top = i == 0, y: CGFloat = (CGFloat(i) + (top ? 0.68 : 0.52)) * tall, w: CGFloat = (CGFloat(i) + 0.35) / CGFloat(n) * 0.92
                return mid(0.5, y, max(0.13, w), tall * (top ? 0.5 : 0.8), top ? "Top" : "Level", bold: top)
            }
        case .gauge:
            // the hottest at the top
            return (0..<n).map { (i: Int) -> Slot in
                let hint = i == 0 ? "Most" : i == n - 1 ? "Calm" : "Between"
                return Slot(box: CGRect(x: 0.27, y: 0.05 + CGFloat(i) * 0.15, width: 0.71, height: 0.13), hint: hint, leading: true)
            }
        }
    }

    static let hub = CGRect(x: 0.34, y: 0.315, width: 0.32, height: 0.19)
    static func ring(_ i: Int, of n: Int) -> CGFloat { 0.42 * (0.4 + 0.6 * CGFloat(i) / CGFloat(max(1, n - 1))) }
    /// Rings stand on one another's foot, which leaves room for words at their tops.
    static func centre(_ i: Int, of n: Int) -> CGFloat { 0.43 + (ring(n - 1, of: n) - ring(i, of: n)) * 0.72 }

    /// The shapes that hold words, for the kinds made of them.
    func nodes(_ n: Int) -> [CGRect] {
        switch self {
        case .cycle, .web:
            let w: CGFloat = self == .web ? 0.28 : 0.3, h: CGFloat = self == .web ? (n > 6 ? 0.14 : 0.17) : 0.15
            return (0..<n).map { i in
                let a = angle(CGFloat(i), of: n)
                return CGRect(x: 0.5 + cos(a) * (0.5 - w / 2) - w / 2, y: 0.41 + sin(a) * (0.41 - h / 2) - h / 2, width: w, height: h)
            }
        case .steps: return (0..<n).map { CGRect(x: 0.08, y: CGFloat($0) * 0.17, width: 0.84, height: 0.12) }
        default: return []
        }
    }
    private func angle(_ i: CGFloat, of n: Int) -> CGFloat { -.pi / 2 + i * 2 * .pi / CGFloat(n) }

    /// The largest writing that fits a place, no larger than `base`.
    static func size(_ words: String, in box: CGSize, base: CGFloat) -> CGFloat {
        let longest = words.split { $0 == " " || $0 == "\n" }.map(\.count).max() ?? 1, lines = CGFloat(words.components(separatedBy: "\n").count)
        let area = (box.width * box.height * 0.8 / (CGFloat(max(1, words.count)) * 0.55 * 1.25)).squareRoot()
        return max(base * 0.4, min(base, area, box.width / (CGFloat(longest) * 0.62), box.height / (lines * 1.25)))
    }

    /// Everything but the words.
    func draw(_ c: GraphicsContext, _ size: CGSize, _ n: Int, _ accent: Color, on paper: Color = .white, look: PageLook? = nil, dyes: Dyes? = nil) {
        let k = size.width, edge = max(1, k * 0.0028)
        // its parts take turns in the look's colours
        var part = 0
        func at(_ r: CGRect) -> CGRect { CGRect(x: r.minX * k, y: r.minY * k, width: r.width * k, height: r.height * k).insetBy(dx: edge / 2, dy: edge / 2) }
        func round(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path { Path(ellipseIn: at(CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))) }
        func outline(_ p: Path, _ color: Color? = nil) { look.ink(c, p, color ?? accent, dyes?.ink.color ?? accent, on: paper, edge) }
        func paint(_ p: Path, _ depth: Double = 0.12) {
            let own = dyes?.turn(part).color ?? accent
            part += 1
            c.fill(p, with: .color((look == .ink ? dyes?.ink.color ?? own : own).opacity(look == .poster ? 0.25 + depth : look == .cut ? 0.14 + depth : depth)))
            outline(p, own)
        }
        func solid(_ p: Path) { c.fill(p, with: .color(paper)); paint(p) }
        func line(_ a: CGPoint, _ b: CGPoint) { outline(Path { $0.move(to: CGPoint(x: a.x * k, y: a.y * k)); $0.addLine(to: CGPoint(x: b.x * k, y: b.y * k)) }) }
        func arrow(_ p: CGPoint, _ a: CGFloat) {
            c.fill(Path { q in
                for (i, t) in [CGFloat(0), 2.5, -2.5].enumerated() { let s = CGPoint(x: (p.x + cos(a + t) * 0.021) * k, y: (p.y + sin(a + t) * 0.021) * k); if i == 0 { q.move(to: s) } else { q.addLine(to: s) } }
                q.closeSubpath()
            }, with: .color(accent))
        }
        switch self {
        case .venn: paint(round(0.32, 0.41, 0.305)); paint(round(0.68, 0.41, 0.305))
        case .three: paint(round(0.345, 0.285, 0.275)); paint(round(0.655, 0.285, 0.275)); paint(round(0.5, 0.555, 0.275))
        case .cycle:
            let box = nodes(n)[0], rx = 0.5 - box.width / 2, ry = 0.41 - box.height / 2
            outline(Path(ellipseIn: at(CGRect(x: 0.5 - rx, y: 0.41 - ry, width: 2 * rx, height: 2 * ry))))
            for i in 0..<n { let a = angle(CGFloat(i) + 0.5, of: n); arrow(CGPoint(x: 0.5 + cos(a) * rx, y: 0.41 + sin(a) * ry), atan2(cos(a) * ry, -sin(a) * rx)) }
            for r in nodes(n) { solid(Path(roundedRect: at(r), cornerRadius: k * 0.03)) }
        case .web:
            for r in nodes(n) { line(CGPoint(x: 0.5, y: 0.41), CGPoint(x: r.midX, y: r.midY)) }
            for r in nodes(n) { solid(Path(ellipseIn: at(r))) }
            solid(Path(ellipseIn: at(Self.hub)))
            c.fill(Path(ellipseIn: at(Self.hub)), with: .color(accent.opacity(0.1)))
        case .rings: for i in (0..<n).reversed() { paint(round(0.5, Self.centre(i, of: n), Self.ring(i, of: n)), 0.1) }
        case .squares:
            let all = CGRect(x: 0, y: 0, width: 1, height: height(n))
            for i in 0..<4 { c.fill(Path(CGRect(x: i % 2 == 0 ? 0 : k / 2, y: i < 2 ? 0 : 0.38 * k, width: k / 2, height: 0.09 * k)), with: .color(accent.opacity(0.12))) }
            outline(Path(at(all)))
            line(CGPoint(x: 0.5, y: 0), CGPoint(x: 0.5, y: 0.76))
            line(CGPoint(x: 0, y: 0.38), CGPoint(x: 1, y: 0.38))
        case .steps:
            for (i, r) in nodes(n).enumerated() {
                paint(Path(roundedRect: at(r), cornerRadius: k * 0.025))
                if i > 0 { line(CGPoint(x: 0.5, y: r.minY - 0.05), CGPoint(x: 0.5, y: r.minY - 0.02)); arrow(CGPoint(x: 0.5, y: r.minY - 0.02), .pi / 2) }
            }
        case .pyramid:
            let tall = height(n) / CGFloat(n)
            for i in 0..<n {
                let a = CGFloat(i) / CGFloat(n) / 2, b = CGFloat(i + 1) / CGFloat(n) / 2, y = CGFloat(i) * tall
                let p = Path { q in
                    q.move(to: CGPoint(x: (0.5 - a) * k, y: y * k)); q.addLine(to: CGPoint(x: (0.5 + a) * k, y: y * k))
                    q.addLine(to: CGPoint(x: (0.5 + b) * k, y: (y + tall) * k)); q.addLine(to: CGPoint(x: (0.5 - b) * k, y: (y + tall) * k)); q.closeSubpath()
                }
                paint(p, 0.26 - 0.2 * Double(i) / Double(n))
            }
        case .gauge:
            let end = 0.04 + CGFloat(n) * 0.15, tube = CGRect(x: 0.1, y: 0.02, width: 0.09, height: end + 0.04), bulb = round(0.145, end + 0.075, 0.075)
            let glass = Path(roundedRect: at(tube), cornerRadius: 0.045 * k)
            c.fill(bulb, with: .color(accent.opacity(0.1)))
            outline(bulb)
            var inside = c
            inside.clip(to: glass)
            inside.fill(glass, with: .color(paper))
            for i in 0...n {
                let y: CGFloat = i == 0 ? 0 : 0.04 + CGFloat(i) * 0.15, foot: CGFloat = i == n ? 1 : 0.04 + CGFloat(i + 1) * 0.15
                inside.fill(Path(CGRect(x: 0, y: y * k, width: k, height: (foot - y) * k)), with: .color(accent.opacity(0.1 + 0.7 * Double(n - i) / Double(n))))
            }
            outline(glass)
            for i in 0..<n { let y = 0.04 + (CGFloat(i) + 0.5) * 0.15; line(CGPoint(x: 0.19, y: y), CGPoint(x: 0.24, y: y)) }
        }
    }
}
