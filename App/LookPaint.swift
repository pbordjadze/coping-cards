import CardKit
import SwiftUI

/// Something a look draws, as large as the space it is in, with room around it for what runs over.
struct Inked: View {
    var spill: CGFloat = 6
    var strokes: (CGSize) -> [Stroke]
    var body: some View {
        Canvas { c, size in
            c.translateBy(x: spill, y: spill)
            c.paint(strokes(CGSize(width: max(0, size.width - 2 * spill), height: max(0, size.height - 2 * spill))))
        }
        .padding(-spill)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A look's paper, behind a page or a screen. `top` is where the art on it ends, for what goes round the edge.
struct PagePaper: View {
    var look: PageLook
    var top: CGFloat?
    var body: some View {
        look.ground.color.overlay {
            Inked(spill: 0) { z in look.grain(z) + (top.map { look.edge(z, from: $0, look.dyes()) } ?? []) }
        }
    }
}

/// The art along the foot of a page, as wide as it is given.
struct LookFoot: View {
    var look: PageLook
    var wide: CGFloat
    /// For white paper: smaller, and twice over where it can be, to stay in the margin.
    var printed = false

    private struct Key: Hashable { var look: PageLook; var white: Bool }
    @MainActor private static var drawn: [Key: [Stroke]] = [:]
    @MainActor private static func art(_ k: Key) -> [Stroke] {
        if let a = drawn[k] { return a }
        let a = k.look.foot(on: k.white ? Tint(1, 1, 1) : nil)
        drawn[k] = a
        return a
    }
    private var twice: Bool { printed && look != .ink && look != .engraved && look != .minarets }

    var body: some View {
        let art = Self.art(Key(look: look, white: printed)), k = twice ? wide / 2 : wide
        Canvas { c, size in
            c.clip(to: Path(CGRect(origin: .zero, size: size)))
            c.paint(art, k)
            guard twice else { return }
            // the other half is its mirror, so the two meet
            c.translateBy(x: wide, y: 0)
            c.scaleBy(x: -1, y: 1)
            c.paint(art, k)
        }
        .frame(width: wide, height: (look.footing * k).rounded(.down))
        .accessibilityHidden(true)
    }
}

/// A screen or a sheet takes on a look: its colours, by day and by night. Without one it is as it was. Nothing in here
/// comes and goes with the look, so a screen keeps its place when the look changes.
struct Wearing: ViewModifier {
    var look: PageLook?
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        let worn: ColorScheme? = look.map { $0.dark ? .dark : .light }
        content
            .scrollContentBackground(look == nil ? .automatic : .hidden)
            .background { if let look { PagePaper(look: look).ignoresSafeArea().transition(.opacity) } }
            .tint(look?.accent.color ?? Theme.accent)
            .toolbarColorScheme(worn, for: .navigationBar, .tabBar)
            .environment(\.colorScheme, worn ?? scheme)
            .environment(\.pageLook, look)
    }
}

extension View {
    func wearing(_ look: PageLook?) -> some View { modifier(Wearing(look: look)) }
}

extension PageLook {
    /// Where the look Create wears is kept.
    static let chosen = "createLook"
    /// Behind the rows of a form that wears it. Nothing leaves the rows as they are.
    static func row(_ look: PageLook?) -> Color? { look.map { $0.surface.color } }
}

extension PageLook? {
    /// A diagram's line, made the way the look makes its others.
    func ink(_ c: GraphicsContext, _ p: Path, _ color: Color, _ ink: Color, on paper: Color, _ edge: CGFloat) {
        func stroke(_ path: Path, _ color: Color, _ wide: CGFloat) { c.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: wide * edge, lineCap: .round, lineJoin: .round)) }
        /// Gone over again by hand, a little off.
        func again(_ turn: Double, _ off: CGFloat) -> Path {
            let b = p.boundingRect
            return p.applying(CGAffineTransform(translationX: b.midX + off, y: b.midY - off).rotated(by: turn).translatedBy(x: -b.midX, y: -b.midY))
        }
        switch self {
        case nil: c.stroke(p, with: .color(color), lineWidth: edge)
        case .cut: stroke(p.offsetBy(dx: edge, dy: 2 * edge), ink.opacity(0.16), 3); stroke(p, color, 2.6)
        case .ink: stroke(p, ink.opacity(0.8), 2.4); stroke(again(0.012, edge), ink.opacity(0.35), 1.4)
        case .glow: stroke(p, color.opacity(0.08), 8); stroke(p, color.opacity(0.16), 4); stroke(p, color, 1.2)
        case .poster: stroke(p, ink, 2)
        case .pencil: stroke(p, color.opacity(0.85), 1.5); stroke(again(0.014, 0.8 * edge), color.opacity(0.5), 1.3)
        case .minarets: stroke(p, ink.opacity(0.8), 1.4); stroke(again(-0.010, 0.7 * edge), ink.opacity(0.45), 1)
        case .engraved: stroke(p, ink, 3.8); stroke(p, paper, 1.8)
        }
    }
}
