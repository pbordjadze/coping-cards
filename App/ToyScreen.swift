import AVFoundation
import PaintByMoonlight
import SwiftUI

/// What a toy says about itself, and what it is showing now.
struct ToyWords: Decodable, Equatable {
    struct Switch: Decodable, Equatable { var label: String; var on: Bool }
    struct Credit: Decodable, Equatable { var credit: String }
    struct Exhibit: Decodable, Equatable {
        struct Link: Decodable, Equatable { var label: String; var url: String }
        var title: String; var by: String; var how: String; var see: Link?
    }
    struct Wing: Decodable, Equatable { var kind: String; var name: String }
    struct Sheet: Decodable, Equatable {
        var page: String; var lines: [String]; var note: String; var switches: [Switch]; var style: Credit?
        var demo: Bool; var wings: [Wing]; var wing: String?; var exhibits: [Exhibit]
    }
    var sheet: Sheet?
    /// A line to read while it shows itself off.
    var caption: String?
}

/// A meditation, and the toy from Terra Forma that goes along with it, drawn by its own code (Toys/): touches, sound, its
/// rules and where it comes from. The toy can also just be played with. Or, in its place, a picture to paint, on Paint by
/// Moonlight's own canvas (Moonlight/).
struct ToyScreen: View {
    var meditation: Meditation
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var play = Play()
    @State private var guide = Guide()
    /// The room around a painting: the phone's own, and the longest line's.
    @State private var safe = EdgeInsets()
    @State private var words = 130.0
    private var toy: Meditation.Toy { meditation.toy }

    /// What passes between the toy and the controls around it.
    @MainActor @Observable final class Play {
        var words: ToyWords?
        var failed = false
        /// Until the first touch, it says what to do.
        var touched = false
        @ObservationIgnored weak var view: ToyUIView?
        var painting: MoonlightPainting?
        var broken: Bool { failed || painting?.failed == true }
        /// What the guide's finger holds before the meditation begins.
        @ObservationIgnored var opening: Meditation.Hand?
        func tell(_ what: Any) { view?.tell(what) }
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black
            if !toy.isPainting {
                ToyView(toy: toy, play: play, opening: meditation.lines.first?.hand).accessibilityLabel(toy.shows)
            } else if let p = play.painting {
                MoonlightCanvas(p, top: safe.top + 59, bottom: safe.bottom + words + 38).allowsHitTesting(guide.state != .ready).accessibilityHidden(guide.state == .ready).transition(.opacity)
            }
            if toy.isPainting, guide.state == .ready {
                // what it will be, where the page will lie, until the page opens, as bright as day
                Image(toy.id + "-whole").resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(16).padding(.top, safe.top + 59).padding(.bottom, safe.bottom + words + 38)
                    .background(Color(red: 0.051, green: 0.051, blue: 0.063)).accessibilityLabel(toy.shows).transition(.opacity)
            }
            if play.broken { ContentUnavailableView("This couldn't start", systemImage: "exclamationmark.triangle", description: Text("Close it and try again.").font(.app(.subheadline))).foregroundStyle(.white) }
        }
        .ignoresSafeArea()
        .overlay(alignment: .top) {
            GlassEffectContainer {
                HStack(spacing: 12) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                    Spacer()
                    if guide.state == .leading {
                        Button(guide.paused ? "Go on" : "Pause", systemImage: guide.paused ? "play" : "pause") { guide.paused.toggle() }
                    } else if guide.state == .free, !play.broken, play.painting?.isStarted != true {
                        Button("Start the meditation", systemImage: "play") { begin() }
                    }
                    if !toy.isPainting { Button("About this", systemImage: "info") { guide.paused = true; play.tell("rules") } }
                }
                .labelStyle(RoundIcon(dark: toy.dark)).font(.app(.headline)).buttonStyle(.glass).buttonBorderShape(.circle).controlSize(.large)
            }
            .padding(.horizontal, 20).padding(.top, 8)
        }
        .background(alignment: .bottom) {
            if toy.isPainting, let l = meditation.lines.filter({ $0.paint != nil }).max(by: { $0.say.count < $1.say.count }) {
                said(l.say, large: true, in: l.paint?.number, breath: "Breathe in").dynamicTypeSize(...DynamicTypeSize.accessibility1).padding(.horizontal, 24).hidden()
                    .onGeometryChange(for: Double.self) { $0.size.height } action: { words = $0 }
            }
        }
        .onGeometryChange(for: EdgeInsets.self) { $0.safeAreaInsets } action: { safe = $0 }
        .overlay(alignment: .bottom) { if !play.broken { foot.dynamicTypeSize(...DynamicTypeSize.accessibility1).padding(.horizontal, 24).padding(.bottom, 24) } }
        .animation(.easeInOut(duration: 0.3), value: play.words?.caption)
        .animation(.easeInOut(duration: 0.6), value: play.touched)
        .animation(.easeInOut(duration: 0.6), value: guide.state)
        .animation(.easeInOut(duration: 0.8), value: guide.place)
        .animation(.easeInOut(duration: 0.8), value: play.painting?.isComplete)
        .animation(.easeInOut(duration: 0.8), value: play.painting == nil)
        .environment(\.colorScheme, toy.dark ? .dark : .light)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .sheet(isPresented: Binding { play.words?.sheet != nil } set: { if !$0 { play.tell("close") } }) { if let s = play.words?.sheet { about(s) } }
        .task { if toy.isPainting, play.painting == nil { await open() } }
        .onChange(of: phase) { if phase == .background { guide.paused = true; play.painting?.rest() } }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification).receive(on: DispatchQueue.main)) { _ in guide.paused = true }
        .onDisappear { guide.stop(); if let p = play.painting { p.rest(); Task { try? await Task.sleep(for: .seconds(1)); Player.settle() } } }
        #if DEBUG
        .onAppear { if !toy.isPainting, shown.hasSuffix("guide") { Task { try? await Task.sleep(for: .seconds(4)); begin(at: 3) } } }
        #endif
    }

    private func begin(at place: Int = 0) { guide.begin(meditation, at: place, with: play) }

    private func open() async {
        guard let file = Bundle.main.url(forResource: toy.id, withExtension: "pbnt"), let p = await MoonlightPainting.open(file, shows: toy.shows) else { play.failed = true; return }
        play.painting = p
        #if DEBUG
        try? await Task.sleep(for: .seconds(1))
        if shown.hasSuffix("guide") { begin(at: 6) }
        if shown.hasSuffix("free") { p.begin(led: false); guide.state = .free; p.lead(1); p.leadOn() }
        if shown.hasSuffix("done") { p.finish(); guide.state = .free }
        #endif
    }
    #if DEBUG
    private var shown: String { UserDefaults.standard.string(forKey: "show") ?? "" }
    #endif

    @ViewBuilder private var foot: some View {
        switch guide.state {
        case .ready:
            VStack(spacing: 14) {
                Text(meditation.title).font(.display(.title)).accessibilityAddTraits(.isHeader)
                Text(meditation.about).fixedSize(horizontal: false, vertical: true)
                Text("About \(meditation.minutes) minutes").font(.app(.subheadline)).opacity(0.9)
                Button { begin() } label: { MainLabel("Begin") }.mainButton()
                Button(toy.isPainting ? "Just paint" : "Just play") { play.painting?.begin(led: false); play.view?.letGo(); guide.state = .free }.padding(.vertical, 6).foregroundStyle(toy.dark ? AnyShapeStyle(.white) : AnyShapeStyle(.tint))
            }
            .multilineTextAlignment(.center)
            .padding(22)
            .frame(maxWidth: 420)
            .glassEffect(in: .rect(cornerRadius: 30))
            .disabled(toy.isPainting && play.painting == nil)
        case .leading:
            if let line = guide.line { said(line.say, large: true, in: line.paint?.number, breath: guide.breath).id(guide.place).opacity(guide.paused ? 0.6 : 1) }
        case .free:
            if let p = play.painting {
                if p.isComplete { PaintedFoot { guide.state = .ready; p.begin(led: false) } done: { dismiss() } } else { PaintRow(painting: p, hint: toy.hint) }
            } else if let line = play.words?.caption ?? (play.touched ? nil : toy.hint) { said(line, large: false) }
        }
    }

    private func said(_ line: String, large: Bool, in number: Int? = nil, breath: String? = nil) -> some View {
        VStack(spacing: 10) {
            if let number, let p = play.painting?.paints.first(where: { $0.id == number }) {
                HStack(spacing: 10) {
                    PaintDot(paint: p, wide: 34)
                    if let breath { Text(breath).font(.app(.callout)).opacity(0.85).id(breath).transition(.opacity) }
                }
                .animation(.easeInOut(duration: 0.8), value: breath).accessibilityHidden(true)
            }
            Text(line).font(large ? .display(.title3, weight: .medium) : .app(.callout)).multilineTextAlignment(.center)
        }
            .padding(.horizontal, large ? 22 : 16).padding(.vertical, large ? 16 : 10)
            .glassEffect(in: .rect(cornerRadius: large ? 26 : 20))
            .transition(.opacity)
            .allowsHitTesting(false)
    }

    private func about(_ s: ToyWords.Sheet) -> some View {
        NavigationStack {
            List {
                if s.page == "rules" {
                    Section { ForEach(s.lines.filter { !$0.hasPrefix("The rules are above") }, id: \.self) { Text($0.replacingOccurrences(of: " The rules are above.", with: "")) } }
                    Section(named: "Change the rules") {
                        ForEach(Array(s.switches.enumerated()), id: \.offset) { i, w in Toggle(w.label, isOn: Binding { w.on } set: { play.tell(["switch": ["i": i, "on": $0] as [String: Any]]) }) }
                    }
                    Section {
                        if s.demo { Button("Show me", systemImage: "play") { play.view?.show() } }
                        if !s.wings.isEmpty { Button("Where this comes from", systemImage: "globe") { play.tell("origins") } }
                    } footer: { if let c = s.style?.credit { Text(c).font(.app(.footnote)) } }
                } else {
                    Picker("About", selection: Binding { s.wing ?? "" } set: { play.tell(["wing": ["kind": $0]]) }) { ForEach(s.wings, id: \.kind) { Text($0.name).tag($0.kind) } }
                        .pickerStyle(.segmented).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                    ForEach(s.exhibits, id: \.title) { e in
                        Section {
                            VStack(alignment: .leading, spacing: 4) { Text(e.title).font(.display(.headline)); Text(e.by).font(.app(.subheadline)).foregroundStyle(.secondary); Text(e.how).padding(.top, 4) }
                            if let see = e.see, let url = URL(string: see.url) { Link(see.label, destination: url) }
                        }
                    }
                }
            }
            .navigationTitle(toy.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if s.page != "rules" { ToolbarItem(placement: .navigation) { Button("Back", systemImage: "chevron.backward") { play.tell("rules") } } }
                ToolbarItem(placement: .confirmationAction) { Button("Done", systemImage: "checkmark") { play.tell("close") } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Just the picture, in a button as large as the ones beside it.
private struct RoundIcon: LabelStyle {
    /// White on a shade of its own, to be seen over whatever is moving behind it.
    var dark = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.icon.frame(width: 22, height: 22).foregroundStyle(dark ? AnyShapeStyle(.white) : AnyShapeStyle(.tint))
            .background { if dark { Circle().fill(.black.opacity(0.38)).padding(-14) } }
    }
}

/// A paint, with its number on it as on the page.
private struct PaintDot: View {
    var paint: MoonlightPainting.Paint
    var wide: CGFloat
    var body: some View {
        Circle().fill(paint.color).frame(width: wide, height: wide)
            .overlay { Circle().strokeBorder(.white.opacity(0.35), lineWidth: 1) }
            .overlay { Text("\(paint.id)").font(.avenir(wide * 0.42, .semibold)).foregroundStyle(paint.dark ? .white : .black) }
    }
}

/// The paints. The one in hand says its name, and one with nothing left to fill steps back.
private struct PaintRow: View {
    var painting: MoonlightPainting
    var hint: String
    var body: some View {
        VStack(spacing: 8) {
            Text(painting.isStarted ? painting.paints.first { $0.id == painting.number }?.name ?? " " : hint).font(.app(.callout)).contentTransition(.opacity)
            // all of them in sight, in two rows
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(50), spacing: 10), count: 5), spacing: 4) {
                ForEach(painting.paints) { p in
                    let held = p.id == painting.number, left = painting.left(p.id)
                    Button { painting.choose(p.id) } label: {
                        PaintDot(paint: p, wide: 42).padding(4).overlay { if held { Circle().strokeBorder(.white, lineWidth: 2.5) } }
                    }
                    .buttonStyle(.plain).disabled(left == 0).opacity(left == 0 ? 0.25 : 1)
                    .accessibilityLabel("\(p.id), \(p.name)").accessibilityValue(left == 0 ? "Done" : "\(left) left").accessibilityAddTraits(held ? .isSelected : [])
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .glassEffect(in: .rect(cornerRadius: 28))
        .animation(.easeInOut(duration: 0.3), value: painting.number)
    }
}

/// Under a finished painting: a last word, the way out, once more, and, small, where the painting is from.
private struct PaintedFoot: View {
    var again: () -> Void
    var done: () -> Void
    init(again: @escaping () -> Void, done: @escaping () -> Void) { self.again = again; self.done = done }
    private static let app = URL(string: "https://apps.apple.com/us/app/paint-by-moonlight/id6823199793")!
    var body: some View {
        VStack(spacing: 10) {
            Text("It's evening. Stay as long as you like.").font(.display(.title3, weight: .medium)).multilineTextAlignment(.center)
            Button(action: done) { MainLabel("Done") }.mainButton()
            HStack(spacing: 0) {
                Button("Paint it again", action: again).padding(.vertical, 8)
                Spacer(minLength: 12)
                Link("Painted with Paint by Moonlight", destination: Self.app).foregroundStyle(.white.opacity(0.75)).padding(.vertical, 8).accessibilityHint("Opens the App Store")
            }
            .font(.app(.footnote))
        }
    }
}

private struct ToyView: UIViewRepresentable {
    var toy: Meditation.Toy
    var play: ToyScreen.Play
    var opening: Meditation.Hand?
    func makeUIView(context: Context) -> ToyUIView { play.opening = opening; let v = ToyUIView(toy, play); play.view = v; return v }
    func updateUIView(_ v: ToyUIView, context: Context) {}
    static func dismantleUIView(_ v: ToyUIView, coordinator: ()) { v.end() }
}

/// The toy's own library draws on this view's layer, once a frame.
final class ToyUIView: UIView {
    override static var layerClass: AnyClass { CAMetalLayer.self }
    private let toy: Meditation.Toy
    private let play: ToyScreen.Play
    private var shell: OpaquePointer?
    private var link: CADisplayLink?
    private var voice: ToyVoice?
    private var fingers: [ObjectIdentifier: UInt64] = [:]
    private var count: UInt64 = 1
    private var over = false
    /// The guide's own unseen finger: what it has yet to do, from when, where it then stays, and whether it is down.
    private var plan: [Meditation.Hand.Move] = []
    private var planned = 0.0
    private var hold: (at: Double, point: CGPoint)?
    private var down: CGPoint?
    /// Where a finger, the guide's or a person's, last was.
    private var last: CGPoint?
    /// The finger a toy that keeps to one follows: the first down.
    private var owner: ObjectIdentifier?
    /// Paused, a toy that goes on by itself stands still, and its clock is this far behind.
    private var still = false
    private var behind = 0.0
    private var drawn = 0.0
    /// When it began to show what to do.
    private var showing: Double?
    /// When the guide was paused, and when a person's finger last left the toy.
    private var waiting: Double?
    private var left = 0.0
    private static let guide: UInt64 = 1 << 40
    private let feels: [String: UIImpactFeedbackGenerator] = ["tick": .init(style: .light), "soft": .init(style: .soft), "firm": .init(style: .medium), "thud": .init(style: .heavy)]
    private var metal: CAMetalLayer { layer as! CAMetalLayer }

    init(_ toy: Meditation.Toy, _ play: ToyScreen.Play) {
        self.toy = toy
        self.play = play
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        backgroundColor = .black
        isAccessibilityElement = true
        accessibilityTraits = .allowsDirectInteraction
        metal.framebufferOnly = true
        let c = NotificationCenter.default
        c.addObserver(self, selector: #selector(away), name: UIApplication.didEnterBackgroundNotification, object: nil)
        c.addObserver(self, selector: #selector(back), name: UIApplication.didBecomeActiveNotification, object: nil)
        c.addObserver(self, selector: #selector(stiller), name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
    }
    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard window != nil, bounds.width > 1, !over else { return }
        let k = window!.screen.nativeScale
        metal.contentsScale = k
        let w = UInt32(bounds.width * k), h = UInt32(bounds.height * k), size = CGSize(width: CGFloat(w), height: CGFloat(h))
        if shell == nil { begin(w, h, k) } else if metal.drawableSize != size { metal.drawableSize = size; toy_resize(shell, w, h, k) }
    }

    private func begin(_ w: UInt32, _ h: UInt32, _ k: Double) {
        metal.drawableSize = CGSize(width: CGFloat(w), height: CGFloat(h))
        toys_choose(toy.id)
        shell = toy_new(Unmanaged.passUnretained(metal).toOpaque(), w, h, k, Bundle.main.resourcePath ?? "")
        guard let shell else { over = true; Task { play.failed = true }; return }
        tell(["frame": ["native_chrome": true]])
        stiller()
        toy_set_night(shell, toy.dark)
        if let synth = toy_synth(shell) { voice = ToyVoice(synth) }
        let l = CADisplayLink(target: self, selector: #selector(tick(_:)))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 120, preferred: 60)
        l.add(to: .main, forMode: .common)
        link = l
        // what it keeps is kept from the start, so the meditation begins where it means to
        if toy.keeps == true, let h = play.opening { guide(h) }
        becomeFirstResponder()
    }

    /// Lets go of all of it. The sound stops before what makes it goes.
    func end() {
        over = true
        link?.invalidate()
        link = nil
        voice?.end()
        voice = nil
        if let shell { toy_free(shell) }
        shell = nil
    }

    @objc private func tick(_ l: CADisplayLink) {
        guard let shell else { return }
        #if DEBUG
        ticked()
        #endif
        let now = l.targetTimestamp
        if let s = showing, now > s + 1, play.words?.caption == nil { showing = nil; stiller() }
        if still, fingers.isEmpty, showing == nil, drawn > 0 { behind += max(0, now - drawn) }
        drawn = now
        if waiting == nil, fingers.isEmpty { lead(shell, now) }
        toy_frame(shell, now - behind)
        if let p = toy_events(shell), let all = try? JSONSerialization.jsonObject(with: Data(String(cString: p).utf8)) as? [[String: Any]] {
            // the phone taps back at the person's own fingers only
            for e in all where e["event"] as? String == "haptic" && !fingers.isEmpty { feels[e["haptic"] as? String ?? "tick"]?.impactOccurred() }
        }
        if let p = toy_chrome(shell), let words = try? JSONDecoder().decode(ToyWords.self, from: Data(String(cString: p).utf8)), words != play.words { play.words = words }
    }

    /// The guide's finger does this next, instead of whatever it was doing. A person's own finger always comes first.
    func guide(_ hand: Meditation.Hand) {
        if toy.keeps == true {
            plan = []
            waiting = nil
            still = false
            planned = CACurrentMediaTime()
            let moves = hand.moves(in: bounds.size, from: last ?? CGPoint(x: bounds.midX, y: bounds.midY))
            if fingers.isEmpty { plan = moves }
            hold = hand.go == true ? nil : moves.last.map { ($0.at, $0.point) }
            return
        }
        letGo()
        planned = CACurrentMediaTime()
        var moving = hand
        moving.hold = nil
        if fingers.isEmpty { plan = moving.moves(in: bounds.size) }
        hold = hand.hold.flatMap { _ in hand.moves(in: bounds.size).last }.map { ($0.at, $0.point) }
    }

    private func lead(_ shell: OpaquePointer, _ now: Double) {
        while let m = plan.first, planned + m.at <= now {
            plan.removeFirst()
            // a stroke that was broken off goes on from here
            toy_pointer(shell, Self.guide, m.phase == 2 ? 2 : down == nil ? 0 : 1, m.point.x, m.point.y, planned + m.at - behind)
            down = m.phase == 2 ? nil : m.point
            last = m.point
            #if DEBUG
            touches += 1
            #endif
        }
        // after a person's own touch, what they did has time to play out
        if plan.isEmpty, down == nil, let h = hold, now >= planned + h.at, toy.keeps == true || now > left + 5 {
            toy_pointer(shell, Self.guide, 0, h.point.x, h.point.y, now - behind)
            down = h.point
            last = h.point
        }
    }

    /// The guide stops where it is, and goes on from there.
    func wait(_ on: Bool, leading: Bool) {
        still = on && leading && toy.keeps == true
        let now = CACurrentMediaTime()
        if on, waiting == nil { waiting = now; if toy.keeps != true { lift() } } else if !on, let w = waiting { planned += now - w; waiting = nil }
    }

    /// The guide's finger leaves the toy to itself.
    func letGo() {
        plan = []
        hold = nil
        waiting = nil
        still = false
        lift()
    }

    /// Its own ghost finger shows what to do, which it wouldn't while it is kept steady.
    func show() {
        guard let shell else { return }
        lift()
        showing = CACurrentMediaTime()
        toy_set_reduce_motion(shell, UIAccessibility.isReduceMotionEnabled)
        tell(["demo": ["t": CACurrentMediaTime() - behind]])
    }

    private func lift() {
        if let p = down, let shell { toy_pointer(shell, Self.guide, 3, p.x, p.y, CACurrentMediaTime() - behind) }
        down = nil
    }

    #if DEBUG
    /// The toy as it looks now, for tests.
    func picture() -> CGImage? {
        var w: UInt32 = 0, h: UInt32 = 0
        guard let shell, let p = toy_snapshot(shell, &w, &h), let data = CGDataProvider(data: Data(bytes: p, count: Int(w * h * 4)) as CFData) else { return nil }
        return CGImage(width: Int(w), height: Int(h), bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: Int(w) * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: data, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
    /// The longest it has gone without a frame.
    private(set) var stood = 0.0
    private(set) var frames = 0
    /// How many of the guide's touches the toy has had.
    private(set) var touches = 0
    private var before = 0.0
    private func ticked() { let now = CACurrentMediaTime(); if frames > 0 { stood = max(stood, now - before) }; before = now; frames += 1 }
    #endif

    /// Something done in the controls, as the toy's library reads it.
    func tell(_ what: Any) {
        guard let shell, let data = try? JSONSerialization.data(withJSONObject: what, options: .fragmentsAllowed) else { return }
        toy_send(shell, String(decoding: data, as: UTF8.self))
    }

    @objc private func away() { link?.isPaused = true; lift(); drawn = 0; if let shell { toy_pause(shell) }; voice?.stop() }
    @objc private func back() { link?.isPaused = false; voice?.start() }
    @objc private func stiller() { if let shell { toy_set_reduce_motion(shell, (toy.steady == true && showing == nil) || UIAccessibility.isReduceMotionEnabled) } }

    private func send(_ touches: Set<UITouch>, _ phase: UInt32) {
        guard let shell else { return }
        if !play.touched { play.touched = true }
        if phase == 0 { plan = []; lift() }
        if phase >= 2 { left = CACurrentMediaTime() }
        for t in touches {
            let key = ObjectIdentifier(t), p = t.location(in: self)
            let id = fingers[key] ?? { defer { count += 1 }; fingers[key] = count; return count }()
            toy_pointer(shell, id, phase, p.x, p.y, t.timestamp - behind)
            if phase >= 2 { fingers[key] = nil }
            if phase == 0, owner == nil { owner = key }
            guard owner == key else { continue }
            last = p
            if phase >= 2 { owner = nil; if toy.keeps == true { hold = hold.map { _ in (0, p) } } }  // it stays where they left it
        }
    }
    override func touchesBegan(_ t: Set<UITouch>, with e: UIEvent?) { send(t, 0) }
    override func touchesMoved(_ t: Set<UITouch>, with e: UIEvent?) { send(t, 1) }
    override func touchesEnded(_ t: Set<UITouch>, with e: UIEvent?) { send(t, 2) }
    override func touchesCancelled(_ t: Set<UITouch>, with e: UIEvent?) { send(t, 3) }

    override var canBecomeFirstResponder: Bool { true }
    override func motionEnded(_ motion: UIEvent.EventSubtype, with e: UIEvent?) { if motion == .motionShake, let shell { toy_shaken(shell, (e?.timestamp ?? CACurrentMediaTime()) - behind) } }
}

/// A toy's sound, made as it is played. The silent switch silences it.
private final class ToyVoice {
    private let synth: OpaquePointer
    private var player: Player?

    init(_ synth: OpaquePointer) {
        self.synth = synth
        start()
    }

    func start() {
        guard player == nil else { return }
        let synth = synth, most = 4096, room = UnsafeMutablePointer<Float>.allocate(capacity: 2 * most)
        player = Player(.ambient, free: { room.deallocate() }) { out, n, rate in
            var done = 0
            while done < n {
                let some = min(most, n - done)
                toy_audio(synth, room, UInt32(some), 2, rate)
                for i in 0..<some { out.0[done + i] = room[2 * i]; out.1[done + i] = room[2 * i + 1] }
                done += some
            }
        }
    }

    func stop() { player?.stop(); player = nil }
    func end() { stop(); toy_synth_free(synth) }
}

/// Plays samples as they are made, and starts again when a call, or a change of headphones, has stopped it.
final class Player {
    typealias Make = (_ out: (UnsafeMutablePointer<Float>, UnsafeMutablePointer<Float>), _ count: Int, _ rate: Double) -> Void
    /// What is playing. Sound that keeps on with the screen locked wins while there is any; the last one out lets other
    /// apps' sound back.
    private static var live: [AVAudioSession.Category] = []
    static func settle() {
        let s = AVAudioSession.sharedInstance()
        if live.isEmpty { try? s.setActive(false, options: .notifyOthersOnDeactivation) } else if live.contains(.playback) { try? s.setCategory(.playback) } else { try? s.setCategory(.ambient, options: .mixWithOthers) }
    }
    private let category: AVAudioSession.Category
    private let make: Make
    private let free: () -> Void
    private var engine: AVAudioEngine?
    private var watching: [NSObjectProtocol] = []

    init(_ category: AVAudioSession.Category, free: @escaping () -> Void = {}, _ make: @escaping Make) {
        self.category = category
        self.make = make
        self.free = free
        Self.live.append(category)
        Self.settle()
        build()
        let c = NotificationCenter.default
        func on(_ name: Notification.Name, _ act: @escaping (Notification) -> Void) { watching.append(c.addObserver(forName: name, object: nil, queue: .main, using: act)) }
        on(AVAudioSession.interruptionNotification) { [weak self] n in
            if n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.ended.rawValue { self?.build() }
        }
        // someone else in this app chose how sound plays: what goes on with the screen locked still wins
        on(AVAudioSession.routeChangeNotification) { n in
            if n.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt == AVAudioSession.RouteChangeReason.categoryChange.rawValue, Self.live.contains(.playback), AVAudioSession.sharedInstance().category != .playback { Self.settle() }
        }
        on(.AVAudioEngineConfigurationChange) { [weak self] n in if let self, n.object as? AVAudioEngine === self.engine { self.build() } }
        on(AVAudioSession.mediaServicesWereResetNotification) { [weak self] _ in Self.settle(); self?.build() }
    }

    private func build() {
        engine?.stop()
        engine = nil
        try? AVAudioSession.sharedInstance().setActive(true)
        let e = AVAudioEngine(), own = e.outputNode.outputFormat(forBus: 0).sampleRate, rate = own > 0 ? own : 48000, make = make
        guard let format = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 2) else { return }
        let node = AVAudioSourceNode(format: format) { _, _, count, list in
            let b = UnsafeMutableAudioBufferListPointer(list)
            guard b.count == 2, let l = b[0].mData?.assumingMemoryBound(to: Float.self), let r = b[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            make((l, r), Int(count), rate)
            return noErr
        }
        e.attach(node)
        e.connect(node, to: e.mainMixerNode, format: format)
        if (try? e.start()) != nil { engine = e }
    }

    var playing: Bool { engine?.isRunning == true }

    /// After this nothing asks for samples.
    func stop() {
        watching.forEach(NotificationCenter.default.removeObserver)
        watching = []
        engine?.stop()
        engine = nil
        if let i = Self.live.firstIndex(of: category) { Self.live.remove(at: i) }
        Self.settle()
        free()
    }
}
