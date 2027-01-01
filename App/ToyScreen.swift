import AVFoundation
import SwiftUI

/// A whole toy from Terra Forma, drawn by its own code (Toys/): touches, sound, its rules and where it comes from.
enum Toy: UInt32, Identifiable {
    case minarets, bay
    var id: UInt32 { rawValue }
}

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

struct ToyScreen: View {
    var toy: Toy
    @Environment(\.dismiss) private var dismiss
    @State private var play = Play()

    /// What passes between the toy and the controls around it.
    @MainActor @Observable final class Play {
        var words: ToyWords?
        var failed = false
        /// Until the first touch, it says what to do.
        var touched = false
        @ObservationIgnored weak var view: ToyUIView?
        func tell(_ what: Any) { view?.tell(what) }
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black
            ToyView(toy: toy, play: play).accessibilityLabel(toy == .bay ? "Dark water that glows where you touch it" : "Two minarets. Tap one to rock it")
            if play.failed { ContentUnavailableView("This couldn't start", systemImage: "exclamationmark.triangle", description: Text("Close it and try again.")).foregroundStyle(.white) }
        }
        .ignoresSafeArea()
        .overlay(alignment: .top) {
            GlassEffectContainer {
                HStack {
                    Button("Close", systemImage: "xmark") { dismiss() }
                    Spacer()
                    Button("About this", systemImage: "info") { play.tell("rules") }
                }
                .labelStyle(.iconOnly).font(.headline).buttonStyle(.glass).buttonBorderShape(.circle).controlSize(.large)
            }
            .padding(.horizontal, 20).padding(.top, 8)
        }
        .overlay(alignment: .bottom) {
            if let line = play.words?.caption ?? (play.touched || play.failed ? nil : toy == .bay ? "Draw on the dark water" : "Tap a minaret, or hold it and rock it") { Text(line).font(.callout).multilineTextAlignment(.center).padding(.horizontal, 16).padding(.vertical, 10).glassEffect().padding(28).transition(.opacity).allowsHitTesting(false) }
        }
        .animation(.easeInOut(duration: 0.3), value: play.words?.caption)
        .animation(.easeInOut(duration: 0.6), value: play.touched)
        .environment(\.colorScheme, toy == .bay ? .dark : .light)
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .sheet(isPresented: Binding { play.words?.sheet != nil } set: { if !$0 { play.tell("close") } }) { if let s = play.words?.sheet { about(s) } }
    }

    private func about(_ s: ToyWords.Sheet) -> some View {
        NavigationStack {
            List {
                if s.page == "rules" {
                    Section { ForEach(s.lines.filter { !$0.hasPrefix("The rules are above") }, id: \.self) { Text($0.replacingOccurrences(of: " The rules are above.", with: "")) } }
                    Section("Change the rules") {
                        ForEach(Array(s.switches.enumerated()), id: \.offset) { i, w in Toggle(w.label, isOn: Binding { w.on } set: { play.tell(["switch": ["i": i, "on": $0] as [String: Any]]) }) }
                    }
                    Section {
                        if s.demo { Button("Show me", systemImage: "play") { play.tell(["demo": ["t": CACurrentMediaTime()]]) } }
                        if !s.wings.isEmpty { Button("Where this comes from", systemImage: "globe") { play.tell("origins") } }
                    } footer: { if let c = s.style?.credit { Text(c) } }
                } else {
                    Picker("About", selection: Binding { s.wing ?? "" } set: { play.tell(["wing": ["kind": $0]]) }) { ForEach(s.wings, id: \.kind) { Text($0.name).tag($0.kind) } }
                        .pickerStyle(.segmented).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                    ForEach(s.exhibits, id: \.title) { e in
                        Section {
                            VStack(alignment: .leading, spacing: 4) { Text(e.title).font(.display(.headline)); Text(e.by).font(.subheadline).foregroundStyle(.secondary); Text(e.how).padding(.top, 4) }
                            if let see = e.see, let url = URL(string: see.url) { Link(see.label, destination: url) }
                        }
                    }
                }
            }
            .navigationTitle(toy == .bay ? Tool.bay.title : Tool.minarets.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if s.page != "rules" { ToolbarItem(placement: .navigation) { Button("Back", systemImage: "chevron.backward") { play.tell("rules") } } }
                ToolbarItem(placement: .confirmationAction) { Button("Done", systemImage: "checkmark") { play.tell("close") } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct ToyView: UIViewRepresentable {
    var toy: Toy
    var play: ToyScreen.Play
    func makeUIView(context: Context) -> ToyUIView { let v = ToyUIView(toy, play); play.view = v; return v }
    func updateUIView(_ v: ToyUIView, context: Context) {}
    static func dismantleUIView(_ v: ToyUIView, coordinator: ()) { v.end() }
}

/// The toy's own library draws on this view's layer, once a frame.
final class ToyUIView: UIView {
    override static var layerClass: AnyClass { CAMetalLayer.self }
    private let toy: Toy
    private let play: ToyScreen.Play
    private var shell: OpaquePointer?
    private var link: CADisplayLink?
    private var voice: ToyVoice?
    private var fingers: [ObjectIdentifier: UInt64] = [:]
    private var count: UInt64 = 1
    private var over = false
    private let feels: [String: UIImpactFeedbackGenerator] = ["tick": .init(style: .light), "soft": .init(style: .soft), "firm": .init(style: .medium), "thud": .init(style: .heavy)]
    private var metal: CAMetalLayer { layer as! CAMetalLayer }

    init(_ toy: Toy, _ play: ToyScreen.Play) {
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
        toys_choose(toy.rawValue)
        shell = toy_new(Unmanaged.passUnretained(metal).toOpaque(), w, h, k, Bundle.main.resourcePath ?? "")
        guard let shell else { over = true; Task { play.failed = true }; return }
        tell(["frame": ["native_chrome": true]])
        stiller()
        toy_set_night(shell, toy == .bay)
        if let synth = toy_synth(shell) { voice = ToyVoice(synth) }
        let l = CADisplayLink(target: self, selector: #selector(tick(_:)))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 120, preferred: 60)
        l.add(to: .main, forMode: .common)
        link = l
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
        toy_frame(shell, l.targetTimestamp)
        if let p = toy_events(shell), let all = try? JSONSerialization.jsonObject(with: Data(String(cString: p).utf8)) as? [[String: Any]] {
            for e in all where e["event"] as? String == "haptic" { feels[e["haptic"] as? String ?? "tick"]?.impactOccurred() }
        }
        if let p = toy_chrome(shell), let words = try? JSONDecoder().decode(ToyWords.self, from: Data(String(cString: p).utf8)), words != play.words { play.words = words }
    }

    /// Something done in the controls, as the toy's library reads it.
    func tell(_ what: Any) {
        guard let shell, let data = try? JSONSerialization.data(withJSONObject: what, options: .fragmentsAllowed) else { return }
        toy_send(shell, String(decoding: data, as: UTF8.self))
    }

    @objc private func away() { link?.isPaused = true; if let shell { toy_pause(shell) }; voice?.stop() }
    @objc private func back() { link?.isPaused = false; voice?.start() }
    @objc private func stiller() { if let shell { toy_set_reduce_motion(shell, UIAccessibility.isReduceMotionEnabled) } }

    private func send(_ touches: Set<UITouch>, _ phase: UInt32) {
        guard let shell else { return }
        if !play.touched { play.touched = true }
        for t in touches {
            let key = ObjectIdentifier(t), p = t.location(in: self)
            let id = fingers[key] ?? { defer { count += 1 }; fingers[key] = count; return count }()
            toy_pointer(shell, id, phase, p.x, p.y, t.timestamp)
            if phase >= 2 { fingers[key] = nil }
        }
    }
    override func touchesBegan(_ t: Set<UITouch>, with e: UIEvent?) { send(t, 0) }
    override func touchesMoved(_ t: Set<UITouch>, with e: UIEvent?) { send(t, 1) }
    override func touchesEnded(_ t: Set<UITouch>, with e: UIEvent?) { send(t, 2) }
    override func touchesCancelled(_ t: Set<UITouch>, with e: UIEvent?) { send(t, 3) }

    override var canBecomeFirstResponder: Bool { true }
    override func motionEnded(_ motion: UIEvent.EventSubtype, with e: UIEvent?) { if motion == .motionShake, let shell { toy_shaken(shell, e?.timestamp ?? CACurrentMediaTime()) } }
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
    private static func settle() {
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
