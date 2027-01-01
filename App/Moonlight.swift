import SwiftUI

// What this app has from Paint by Moonlight, whose family it belongs to: its four-point star, its crescent, its waxing
// moon, its curve for things that settle, and the night that paints itself. Gold is for these and nothing else.

enum Brand {
    /// The app's name, as the Home Screen has it: `project.yml` is the one place it is written.
    static let name = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? ""
}

extension Animation {
    /// A little slower than the system's, settling like a sheet of paper laid down.
    static var settle: Animation { .spring(duration: 0.6, bounce: 0.18) }
}

/// A star with four long arms.
struct Sparkle: Shape {
    /// How far its sides stand off the middle: 0 gives arms as thin as needles.
    var pinch: CGFloat = 0.133
    func path(in r: CGRect) -> Path {
        let c = CGPoint(x: r.midX, y: r.midY), x = r.width / 2 * pinch, y = r.height / 2 * pinch
        return Path { p in
            p.move(to: CGPoint(x: c.x, y: r.minY))
            p.addQuadCurve(to: CGPoint(x: r.maxX, y: c.y), control: CGPoint(x: c.x + x, y: c.y - y))
            p.addQuadCurve(to: CGPoint(x: c.x, y: r.maxY), control: CGPoint(x: c.x + x, y: c.y + y))
            p.addQuadCurve(to: CGPoint(x: r.minX, y: c.y), control: CGPoint(x: c.x - x, y: c.y + y))
            p.addQuadCurve(to: CGPoint(x: c.x, y: r.minY), control: CGPoint(x: c.x - x, y: c.y - y))
            p.closeSubpath()
        }
    }
}

/// The crescent: the outer arc of one circle and the inner arc of a smaller one, set off up and to the right.
enum Crescent {
    static func path(in r: CGRect) -> Path {
        let s = r.width / 52, middle = CGPoint(x: r.midX, y: r.midY), bite = CGPoint(x: middle.x + 6.41 * s, y: middle.y - 2.89 * s)
        return Path { p in
            p.addArc(center: middle, radius: 26 * s, startAngle: .degrees(-81.75), endAngle: .degrees(-326.7), clockwise: true)
            p.addArc(center: bite, radius: 23 * s, startAngle: .degrees(48.24), endAngle: .degrees(263.31), clockwise: false)
            p.closeSubpath()
        }
    }
}

/// The lit part of a moon, from new (0) to full (1), growing from the right as it does in the north.
struct MoonPhase: Shape {
    var full: Double
    /// Past full the light leaves from the right. It turns at once, and never through a sliver, as a mirrored view would.
    var waning = false
    var animatableData: Double { get { full } set { full = newValue } }

    func path(in rect: CGRect) -> Path {
        let f = max(0, min(full, 1)), r = min(rect.width, rect.height) / 2, c = CGPoint(x: rect.midX, y: rect.midY)
        guard f > 0.001, r > 0 else { return Path() }
        // the edge of the light is half an ellipse, bulging toward the lit side before the half moon and away from it after
        let k = 0.55228475 * r, x = r * (1 - 2 * f)
        let waxing = Path { p in
            p.move(to: CGPoint(x: c.x, y: c.y - r))
            p.addCurve(to: CGPoint(x: c.x + r, y: c.y), control1: CGPoint(x: c.x + k, y: c.y - r), control2: CGPoint(x: c.x + r, y: c.y - k))
            p.addCurve(to: CGPoint(x: c.x, y: c.y + r), control1: CGPoint(x: c.x + r, y: c.y + k), control2: CGPoint(x: c.x + k, y: c.y + r))
            p.addCurve(to: CGPoint(x: c.x + x, y: c.y), control1: CGPoint(x: c.x + x * 0.55228475, y: c.y + r), control2: CGPoint(x: c.x + x, y: c.y + k))
            p.addCurve(to: CGPoint(x: c.x, y: c.y - r), control1: CGPoint(x: c.x + x, y: c.y - k), control2: CGPoint(x: c.x + x * 0.55228475, y: c.y - r))
            p.closeSubpath()
        }
        return waning ? waxing.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 2 * c.x, ty: 0)) : waxing
    }
}

/// A gold moon on its own bit of night, so it shows on paper by day too.
struct Moon: View {
    var full: Double
    /// Past full, it goes the other way: the light leaves from the right.
    var waning = false
    var body: some View {
        ZStack {
            Circle().fill(Theme.midnight)
            MoonPhase(full: full, waning: waning).fill(LinearGradient(colors: [Theme.goldLight, Theme.gold], startPoint: .topLeading, endPoint: .bottomTrailing)).padding(1.5)
            Circle().strokeBorder(Theme.gold.opacity(0.55), lineWidth: 1)
        }
        .accessibilityHidden(true)
    }
}

/// A star to light: an outline until it is found.
struct Star: View {
    var lit = true
    var body: some View {
        Group {
            if lit { Sparkle().fill(Theme.gold).stroke(Theme.goldEdge, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round)) } else { Sparkle().stroke(Theme.outline, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round)) }
        }
        .accessibilityHidden(true)
    }
}

/// Waiting, as a moon that fills and empties.
struct MoonWait: View {
    var words = ""
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        VStack(spacing: 14) {
            TimelineView(.animation(minimumInterval: 1 / 30, paused: still)) { t in
                // a moment in the dark at each end would look like nothing was happening, so it is never quite new
                let along = t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.8) / 2.8
                Moon(full: still ? 0.3 : 0.06 + 0.94 * (0.5 - 0.5 * cos(along * 2 * .pi)), waning: !still && along > 0.5).frame(width: 34, height: 34)
            }
            if !words.isEmpty { Text(words).font(.subheadline).foregroundStyle(Theme.quiet) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words.isEmpty ? "Working" : words)
    }
}

/// A night drawn on an index card, in outline, that paints itself once: for a place with nothing in it yet.
struct NightCard: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var painted = 0.0
    var body: some View {
        NightSketch(painted: painted, spreads: !still)
            .aspectRatio(NightSketch.size.width / NightSketch.size.height, contentMode: .fit)
            .background { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.surface).shadow(color: .black.opacity(0.14), radius: 12, y: 6) }
            .overlay(alignment: .top) { Tape(.moonlight, seed: 4).frame(width: 76, height: 20).rotationEffect(.degrees(2)).offset(y: -11) }
            .rotationEffect(.degrees(-2.5))
            .onAppear { withAnimation(.easeInOut(duration: still ? 0.8 : 3.4).delay(0.5)) { painted = 1 } }
            .accessibilityHidden(true)
    }
}

private struct NightSketch: View, Animatable {
    /// 0 is the outlines and their numbers; 1 is every area painted and the stars out.
    var painted: Double
    /// The paint spreads from each number; otherwise it only fades in.
    var spreads: Bool
    var animatableData: Double { get { painted } set { painted = newValue } }

    static let size = CGSize(width: 300, height: 190)
    private static let ridge = [CGPoint(x: 70, y: 70), CGPoint(x: 118, y: 118), CGPoint(x: 170, y: 58), CGPoint(x: 240, y: 128), CGPoint(x: 300, y: 98)]

    private struct Area {
        var number: String, at: CGPoint, paint: Color, shape: Path
        /// When its paint starts, and how long it takes, as shares of the whole.
        var from: Double, long: Double
        func amount(_ t: Double) -> Double { max(0, min((t - from) / long, 1)) }
    }

    private static let mountains = Path { p in p.move(to: CGPoint(x: 0, y: 140)); p.addLines([CGPoint(x: 0, y: 140)] + ridge) }
    private static let shore = Path { p in p.move(to: CGPoint(x: 0, y: 162)); p.addCurve(to: CGPoint(x: 300, y: 158), control1: CGPoint(x: 80, y: 148), control2: CGPoint(x: 200, y: 152)) }
    /// What is under a line, down to the card's foot; the next area is laid over it.
    private static func under(_ line: Path) -> Path { var p = line; p.addLine(to: CGPoint(x: 300, y: 190)); p.addLine(to: CGPoint(x: 0, y: 190)); p.closeSubpath(); return p }
    private static let areas = [
        Area(number: "1", at: CGPoint(x: 112, y: 32), paint: Color(red: 0.18, green: 0.25, blue: 0.44), shape: Path(CGRect(origin: .zero, size: size)), from: 0, long: 0.4),
        Area(number: "4", at: CGPoint(x: 168, y: 112), paint: Color(red: 0.482, green: 0.247, blue: 0.494), shape: under(mountains), from: 0.3, long: 0.35),
        Area(number: "2", at: CGPoint(x: 150, y: 173), paint: Color(red: 0.31, green: 0.40, blue: 0.57), shape: under(shore), from: 0.55, long: 0.3),
    ]
    private static let moon = Crescent.path(in: CGRect(x: 212, y: 24, width: 50, height: 50))
    private static let stars = [CGRect(x: 44, y: 24, width: 22, height: 22), CGRect(x: 142, y: 44, width: 13, height: 13), CGRect(x: 276, y: 78, width: 9, height: 9)].map { Sparkle(pinch: 0.1).path(in: $0) }

    var body: some View {
        Canvas { c, size in
            c.scaleBy(x: size.width / Self.size.width, y: size.height / Self.size.height)
            c.clip(to: Path(roundedRect: CGRect(origin: .zero, size: Self.size), cornerRadius: 10))
            paint(c)
            lines(c)
        }
    }

    /// Each area covers what the one before it ran over, so the sky's paint can't be seen through a hill still bare.
    private func paint(_ c: GraphicsContext) {
        for (i, area) in Self.areas.enumerated() {
            let t = area.amount(painted)
            var layer = c
            layer.clip(to: area.shape)
            if i > 0, painted > 0 { layer.fill(area.shape, with: .color(Theme.surface)) }
            guard t > 0 else { continue }
            if spreads {
                let reach = 270 * t
                layer.clip(to: Path(ellipseIn: CGRect(x: area.at.x - reach, y: area.at.y - reach, width: 2 * reach, height: 2 * reach)))
                layer.fill(area.shape, with: .color(area.paint))
            } else { layer.fill(area.shape, with: .color(area.paint.opacity(t))) }
        }
    }

    private func lines(_ c: GraphicsContext) {
        let pen = StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round), out = max(0, min((painted - 0.8) / 0.2, 1))
        c.stroke(Self.mountains, with: .color(Theme.outline), style: pen)
        c.stroke(Self.shore, with: .color(Theme.outline), style: pen)
        c.stroke(Self.moon, with: .color(Theme.gold), style: pen)
        c.fill(Self.moon, with: .color(Theme.gold.opacity(out)))
        for star in Self.stars {
            c.stroke(star, with: .color(Theme.outline.opacity(1 - out)), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
            c.fill(star, with: .color(Theme.gold.opacity(out)))
        }
        for area in Self.areas {
            var layer = c
            layer.opacity = 1 - area.amount(painted)
            layer.draw(Text(verbatim: area.number).font(.system(size: 20, weight: .heavy, design: .serif)).foregroundStyle(Theme.quiet), at: area.at)
        }
    }
}

/// The library's first few things come out one at a time, in an uneven order, as stars do. Once a launch: after that, and on
/// the way back from a card, they are simply there.
@MainActor private enum StarsComeOut {
    static var until: Date?
    static func wait(_ place: Int) -> Double? {
        let end = until ?? .now.addingTimeInterval(1.2)
        until = end
        guard .now < end else { return nil }
        let order = [2, 0, 4, 1, 5, 3]
        return 0.13 * Double(place < order.count ? order[place] : order.count)
    }
}

private struct ComesOut: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var still
    /// Decided as it is first made; nothing once it is out.
    @State private var wait: Double?
    init(_ place: Int) { _wait = State(initialValue: StarsComeOut.wait(place)) }
    func body(content: Content) -> some View {
        let hidden = wait != nil && !still
        content.opacity(hidden ? 0 : 1).offset(y: hidden ? 6 : 0)
            .onAppear { if let w = wait { withAnimation(still ? nil : .easeOut(duration: 0.8).delay(w)) { wait = nil } } }
    }
}

extension View {
    func comesOut(_ place: Int) -> some View { modifier(ComesOut(place)) }
}
