import CardKit
import SwiftUI

extension Tint {
    var color: Color { Color(.sRGB, red: Double(r), green: Double(g), blue: Double(b)) }
}

extension GraphicsContext {
    /// Puts strokes down, back to front, `k` points to each of their units.
    func paint(_ all: [Stroke], _ k: CGFloat = 1) {
        for s in all {
            let path = Path { p in p.addLines(s.points.map { CGPoint(x: $0.x * k, y: $0.y * k) }); if s.line == nil { p.closeSubpath() } }
            let color = Shading.color(s.tint.color.opacity(s.alpha))
            if let line = s.line { stroke(path, with: color, style: StrokeStyle(lineWidth: line * k, lineCap: .round, lineJoin: .round)) } else { fill(path, with: color) }
        }
    }
}

extension EnvironmentValues {
    /// The look a screen wears, where it wears one.
    @Entry var pageLook: PageLook?
}

extension PageLook {
    /// How heavy its titles are.
    var titleWeight: Font.Weight { switch self { case .cut: .black; case .glow: .light; case .ink, .engraved: .regular; case .poster, .pencil, .minarets: .bold } }
    /// Its titles' lettering, for a screen: it grows with the phone's text size.
    @MainActor func lettering(_ size: CGFloat, _ style: Font.TextStyle, _ weight: Font.Weight? = nil) -> Font {
        Faces.member(titleFace, weight ?? titleWeight, false).map { .custom($0, size: size, relativeTo: style) } ?? .system(style, weight: weight ?? titleWeight)
    }
}

/// A look's art, as wide as it is given.
struct LookArt: View {
    var look: PageLook
    /// How wide it is, in points, and about how tall, in widths.
    var wide: CGFloat
    var about: CGFloat
    /// What it is printed on, when that isn't the look's own paper.
    var paper: Tint?

    private struct Key: Hashable { var look: PageLook; var about: CGFloat; var white: Bool }
    @MainActor private static var drawn: [Key: [Stroke]] = [:]
    @MainActor private static func art(_ k: Key) -> [Stroke] {
        if let a = drawn[k] { return a }
        let a = k.look.art(k.look.height(k.about), on: k.white ? Tint(1, 1, 1) : nil)
        drawn[k] = a
        return a
    }
    /// A whole number of points, so nothing under it shows along its foot.
    static func tall(_ look: PageLook, _ wide: CGFloat, _ about: CGFloat) -> CGFloat { (look.height(about) * wide).rounded(.down) }

    var body: some View {
        let art = Self.art(Key(look: look, about: about, white: paper != nil)), k = wide
        Canvas { c, size in
            c.clip(to: Path(CGRect(origin: .zero, size: size)))
            c.paint(art, k)
        }
        .frame(width: wide, height: Self.tall(look, wide, about))
        .accessibilityHidden(true)
    }
}
