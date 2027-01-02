import Foundation
import PaintCore
import SwiftUI
import UIKit
import simd

/// A painting from Paint by Moonlight, on its own canvas: number by number, each shape filling from where it is touched,
/// with a note for each. Someone paints it themselves, or is led, and then the shapes they leave fill on their own.
@Observable public final class MoonlightPainting {
    public struct Paint: Identifiable, Sendable {
        /// Its number on the page.
        public let id: Int
        public let name: String
        public let color: Color
        /// Dark enough for a white number.
        public let dark: Bool
    }

    public let paints: [Paint]
    /// The number in hand.
    public var number: Int? { session.selectedColor.map { $0 + 1 } }
    public func left(_ number: Int) -> Int { session.remainingByColor.indices.contains(number - 1) ? session.remainingByColor[number - 1] : 0 }
    public var isStarted: Bool { session.isStarted }
    public var isComplete: Bool { session.isComplete }
    /// The phone can't draw it.
    public internal(set) var failed = false

    let session: PaintingSession
    /// Paint spreads this many times slower than it does in Paint by Moonlight.
    private(set) var pace: Float = 1
    private(set) var led = false
    /// What the picture shows, for someone who can't see it.
    private let shows: String
    @ObservationIgnored weak var page: CanvasView?
    @ObservationIgnored private var leading: Int?
    /// When the person last painted or moved the page.
    @ObservationIgnored private var touched: ContinuousClock.Instant?
    @ObservationIgnored private var melody = PaintingMelody()
    @ObservationIgnored private let sounds = SoundPlayer()
    @ObservationIgnored private let haptics = HapticsPlayer()

    /// Reads a painting (`tools/moonlight/make.sh` makes them). Nothing for a file that isn't one.
    public static func open(_ file: URL, shows: String) async -> MoonlightPainting? {
        guard let template = await Background.run({ try? Template(encoded: Data(contentsOf: file)) }) else { return nil }
        // making the canvas ready takes a while, and would hold up the screen
        _ = await RenderContext.ready()
        return await MoonlightPainting(.make(template: template, nicknameSeed: 24, nicknameVersion: 2), shows)
    }

    private init(_ session: PaintingSession, _ shows: String) {
        self.session = session
        self.shows = shows
        let t = session.template
        paints = t.palette.indices.map { i in
            let c = t.palette[i].rgb, r = Double(c.x), g = Double(c.y), b = Double(c.z)
            return Paint(id: i + 1, name: session.colorNicknames[i] ?? session.colorTitles[i],
                         color: Color(t.colorSpace == .displayP3 ? .displayP3 : .sRGB, red: r, green: g, blue: b), dark: 0.3 * r + 0.59 * g + 0.11 * b < 0.62)
        }
        // the night's bells and stars, at any hour
        UserDefaults.era.register(defaults: [SettingsKey.sky: Sky.moon.rawValue])
        session.onEvent { [weak self] in self?.heard($0) }
        sounds.prepare(sky: .moon)
        haptics.prepare()
    }

    /// An empty page again. When someone is led, paint spreads as slowly as a breath out, and no touch is a wrong one.
    public func begin(led: Bool) {
        self.led = led
        pace = led ? 6 : 1
        leading = nil
        touched = nil
        session.autoAdvance = !led
        if session.isStarted { session.reset() }
        session.select(color: led ? nil : session.firstIncompleteColor())
        page?.touches = led ? self : nil
        if let page, page.window != nil { page.zoomToFit(animated: !page.reduceMotion) }
    }

    /// The person's own choice of paint.
    public func choose(_ number: Int) {
        guard left(number) > 0 else { return }
        session.select(color: number - 1)
        haptics.tick()
    }

    /// The guide takes up this number. What is left of the one before it fills.
    public func lead(_ number: Int) {
        guard paints.indices.contains(number - 1), leading != number - 1 else { return }
        if let leading { fill(unpainted(leading)) }
        leading = number - 1
        session.select(color: number - 1)
    }

    /// The guide fills the next shape of its number, from the top of the page down, unless the person is painting.
    public func leadOn() {
        guard let leading, !isBusy else { return }
        fill(Array(unpainted(leading).prefix(1)))
    }

    /// Everything still empty fills.
    public func finish() { fill(session.template.regions.indices.filter { !session.isPainted($0) }) }

    /// The sounds rest until the next one.
    public func rest() { sounds.rest() }

    private var isBusy: Bool { touched.map { ContinuousClock.now - $0 < .seconds(6) } ?? false }

    private func unpainted(_ color: Int) -> [Int] {
        session.template.regions.indices.filter { session.colorOf($0) == color && !session.isPainted($0) }.sorted { place($0).y < place($1).y }
    }

    private func place(_ region: Int) -> SIMD2<Float> { session.template.anchor(ofRegion: region) }

    private func fill(_ regions: [Int]) {
        guard let first = regions.first else { return }
        session.applyFriend(painted: regions, unpainted: [], from: place(first))
    }

    func moved() { touched = .now }

    private func heard(_ event: PaintEvent) {
        let own = !session.isApplyingFriend
        switch event {
        case .painted:
            if own { touched = .now; haptics.paint(strength: 0.3, duration: led ? 0.8 : 0.4) }
            sounds.paint(melody.next(at: .now, under: .moon), velocity: own ? 0.7 : 0.45)
        case .colorCompleted:
            if !session.isComplete { sounds.colorComplete(sky: .moon, from: melody.latest) }
        case .artworkCompleted:
            sounds.celebrate(sky: .moon)
        default: break
        }
    }
}

/// While someone is led, the page's touches come here: any shape they reach fills, whatever its number, so none is wrong.
extension MoonlightPainting: CanvasTouches {
    func canvas(_ canvas: CanvasView, touched point: SIMD2<Float>, phase: CanvasTouchPhase) -> Bool {
        let empty: (SIMD2<Float>) -> Int? = { [session] in session.template.region(at: $0).flatMap { session.isPainted($0) ? nil : $0 } }
        var region = empty(point)
        if region == nil, phase == .tap || phase == .began {
            // a fingertip beside a small one counts
            let reach = Float(14 / max(canvas.pointsPerUnit, 0.01))
            region = (0..<8).lazy.compactMap { i in let a = Float(i) * .pi / 4; return empty(point + reach * SIMD2(cos(a), sin(a))) }.first
        }
        if let region { session.paint([region], from: point, animated: true) } else { moved() }
        return true
    }

    func canvas(_ canvas: CanvasView, speak region: Int) -> (label: String, value: String) {
        let paint = paints[session.colorOf(region)]
        return ("\(paint.id), \(paint.name)", session.isPainted(region) ? "Painted" : "Empty")
    }

    func canvasSummary(_ canvas: CanvasView) -> (label: String, value: String) {
        (shows, "\(session.remainingByColor.reduce(0, +)) shapes left")
    }
}

/// The page, over the whole screen, clear of the controls around it. Pinch to come closer.
public struct MoonlightCanvas: UIViewRepresentable {
    private let painting: MoonlightPainting
    private let insets: UIEdgeInsets
    @Environment(\.accessibilityReduceMotion) private var still

    public init(_ painting: MoonlightPainting, top: CGFloat, bottom: CGFloat) {
        self.painting = painting
        insets = UIEdgeInsets(top: top, left: 0, bottom: bottom, right: 0)
    }

    public func makeUIView(context: Context) -> UIView {
        let view = CanvasView(session: painting.session)
        // light paper in a dark room: the night is what gets painted
        view.overrideUserInterfaceStyle = .dark
        view.onHandChange = { [weak painting] _ in painting?.moved() }
        painting.page = view
        view.touches = painting.led ? painting : nil
        if !view.isRenderable { Task { painting.failed = true } }
        return view
    }

    public func updateUIView(_ view: UIView, context: Context) {
        guard let view = view as? CanvasView else { return }
        if view.chromeInsets != insets { view.chromeInsets = insets }
        view.reduceMotion = still
        painting.session.reduceMotion = still
        view.fillDurationScale = painting.pace
    }

    public static func dismantleUIView(_ view: UIView, coordinator: ()) { (view as? CanvasView)?.tearDown() }
}
