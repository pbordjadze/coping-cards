import CardKit
import SwiftUI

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
            for s in art {
                let path = Path { p in p.addLines(s.points.map { CGPoint(x: $0.x * k, y: $0.y * k) }); if s.line == nil { p.closeSubpath() } }
                let color = GraphicsContext.Shading.color(s.tint.color.opacity(s.alpha))
                if let line = s.line { c.stroke(path, with: color, style: StrokeStyle(lineWidth: line * k, lineCap: .round, lineJoin: .round)) } else { c.fill(path, with: color) }
            }
        }
        .frame(width: wide, height: Self.tall(look, wide, about))
        .accessibilityHidden(true)
    }
}

/// The looks in a row, to choose one: plain first, and then whatever else is offered.
struct LookRow<More: View>: View {
    @Binding var look: PageLook?
    /// Something else is chosen, so none of these is.
    var elsewhere = false
    @ViewBuilder var more: More

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) {
                LookTile(name: "Plain", on: look == nil && !elsewhere, tap: { look = nil }) {
                    Color.white.overlay { VStack(alignment: .leading, spacing: 7) { Tape(.waves, seed: 3).frame(width: 44, height: 12).rotationEffect(.degrees(-3)); ForEach(0..<3, id: \.self) { _ in Capsule().fill(.black.opacity(0.15)).frame(width: 64, height: 3) } } }
                }
                ForEach(PageLook.allCases) { l in
                    LookTile(name: l.rawValue, on: look == l && !elsewhere, tap: { look = l }) { l.ground.color.overlay(alignment: .top) { LookArt(look: l, wide: 200, about: 0.37) } }
                }
                more
            }
            .padding(.vertical, 4)
        }
    }
}

struct LookTile<Picture: View>: View {
    var name: String
    var on: Bool
    var tap: () -> Void
    @ViewBuilder var picture: Picture
    var body: some View {
        Button(action: tap) {
            VStack(spacing: 6) {
                picture.frame(width: 104, height: 74).clipShape(.rect(cornerRadius: 12))
                    .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.1), lineWidth: 0.5) }
                    .padding(3).overlay { if on { RoundedRectangle(cornerRadius: 15).strokeBorder(.tint, lineWidth: 2.5) } }
                Text(name).font(.caption.weight(on ? .semibold : .regular)).foregroundStyle(Color.primary).lineLimit(1).frame(width: 110)
            }
        }
        .buttonStyle(Pressable())
        .accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
    }
}

extension Handout {
    /// Its look, unless it is from a newer app than this.
    var style: PageLook? { look.flatMap(PageLook.init) }

    /// The same words in another look. What was chosen for single pieces stays.
    func wearing(_ l: PageLook?) -> Handout {
        var h = self
        h.look = l?.rawValue
        h.letters = .serif
        h.face = l?.face
        h.titleFace = l?.titleFace
        h.centered = l.map(\.centered)
        h.color = nil
        h.dress = nil
        h.tape = l == nil ? .waves : nil
        return h
    }
}
