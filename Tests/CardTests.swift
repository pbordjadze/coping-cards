@testable import CopingCards
import PaintByMoonlight
import CardKit
import PDFKit
import SwiftUI
import WidgetKit
import XCTest

/// Runs in the simulator inside the app. Pictures go to $OUT, for looking at.
final class CardTests: XCTestCase {
    private func sample() throws -> Pixels {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "Sample", withExtension: "jpg"))
        return try XCTUnwrap(Pixels(XCTUnwrap(UIImage(contentsOfFile: url.path)), long: 3000))
    }

    private func write(_ image: UIImage?, _ name: String) throws {
        guard let out = ProcessInfo.processInfo.environment["OUT"] else { return }
        try XCTUnwrap(image?.pngData()).write(to: URL(fileURLWithPath: out).appending(path: name + ".png"))
    }

    func testTheSampleIsFoundAndTakenApart() throws {
        let photo = try sample(), found = try XCTUnwrap(Scan.detect(photo))
        XCTAssertTrue(found.sure)
        // where the made-up photo's corners were put
        for (a, b) in zip(found.quad, [(0.1260, 0.3196), (0.8601, 0.2795), (0.9333, 0.6200), (0.0728, 0.6653)]) {
            XCTAssertEqual(a.x, b.0, accuracy: 0.005)
            XCTAssertEqual(a.y, b.1, accuracy: 0.005)
        }
        let g = Scan.guessSize(found.quad, width: photo.width, height: photo.height)
        XCTAssertEqual(g.size, .threeByFive)
        let clean = Scan.clean(Scan.straighten(photo, found.quad, size: g.size, long: 1800, upright: g.upright)).image
        let start = Date.now, kit = Kit(card: clean)
        print("lifted in \(Date.now.timeIntervalSince(start)) s")
        XCTAssertEqual(kit.faces, [.card, .words, .sticker, .pattern])
        try write(clean.image, "clean")
        try write(kit.lockScreen(Style(), width: 1206, height: 2622).image, "lock")
    }

    func testPicturesKeepTheirColorsAndClearness() throws {
        var p = Pixels(width: 2, height: 1)
        p.data = [200, 40, 90, 255, 10, 220, 30, 255]
        XCTAssertEqual(Pixels(p.image, long: 100)?.data, p.data)
        p.data[7] = 0
        XCTAssertEqual(p.image.cgImage?.alphaInfo, .last)
    }

    func testACardComesBackFromDiskAsItWas() throws {
        var card = CopingCards.SavedCard(name: "Wave / pass", front: .init(quad: [Point(0, 0), Point(1, 0), Point(1, 1), Point(0, 1)], size: .square, upright: false))
        card.leaving = [2, 5]
        card.style.layout = .scattered
        card.key = CopingCards.Online.newKey()
        XCTAssertNotNil(card.key?.wholeMatch(of: #/[0-9a-f]{32}/#))
        try CopingCards.Shelf.write(card)
        defer { CopingCards.Shelf.delete(card.id) }
        let back = try XCTUnwrap(CopingCards.Shelf.cards().first { $0.id == card.id })
        XCTAssertEqual(back.name, card.name)
        XCTAssertEqual(back.front, card.front)
        XCTAssertEqual(back.leaving, card.leaving)
        XCTAssertEqual(back.style, card.style)
        XCTAssertEqual(back.key, card.key)
    }

    func testADifferentCardEachDay() {
        let q = [Point(0, 0), Point(1, 0), Point(1, 1), Point(0, 1)]
        let cards = (0..<3).map { SavedCard(made: Date(timeIntervalSince1970: Double($0)), front: Scanned(quad: q, size: .square, upright: false)) }
        let days = (0..<3).compactMap { Shelf.today(cards, Date(timeIntervalSince1970: 1e9 + Double($0) * 86400))?.id }
        XCTAssertEqual(Set(days).count, 3)
        XCTAssertNil(Shelf.today([]))
    }

    @MainActor func testTheWidgetsDraw() throws {
        let photo = try sample(), s = Studio.find(photo).scan, kit = Kit(card: Studio.clean(Studio.straighten(photo, s), s))
        for (shape, size) in [(WidgetShape.small, CGSize(width: 170, height: 170)), (.medium, CGSize(width: 364, height: 170))] {
            let view = CardWidgetView(entry: CardEntry(date: .now, id: UUID(), name: "Box breathing", picture: kit.widget(.card, shape, Style()).image))
            let r = ImageRenderer(content: view.frame(width: size.width, height: size.height))
            r.scale = 3
            try write(r.uiImage, "widget-\(shape.rawValue)")
        }
        let lock = ImageRenderer(content: LockCardView(entry: CardEntry(date: .now, id: UUID(), name: "Box breathing", picture: kit.lockWidget().image)).frame(width: 172, height: 76).background(.blue))
        lock.scale = 3
        try write(lock.uiImage, "widget-lock")
    }

    @MainActor func testTheTappedWidgetsDraw() throws {
        for (name, e) in [("box-in", StepEntry(date: .now)), ("box-out", StepEntry(date: .now, place: 2)), ("senses", StepEntry(date: .now, exercise: .senses, place: 1))] {
            let r = ImageRenderer(content: StepWidgetView(entry: e).padding(16).frame(width: 170, height: 170).background(Theme.paper))
            r.scale = 3
            try write(r.uiImage, "widget-\(name)")
        }
        // and in every look, which the widget's own list must hold
        XCTAssertEqual(Set(StepWear.allCases.compactMap(\.look)), Set(PageLook.allCases))
        XCTAssertEqual(Set(Wear.allCases.compactMap { $0.look(nil) }), Set(PageLook.allCases))
        let small = CGSize(width: 158, height: 158)
        for l in PageLook.allCases {
            for (name, e, place) in [("box-in", Exercise.box, 0), ("box-out", .box, 2), ("senses", .senses, 0), ("senses-3", .senses, 2)] {
                let set = try XCTUnwrap(StepSet.made(l, e, small))
                let r = ImageRenderer(content: StepWidgetView(entry: StepEntry(date: .now, exercise: e, place: place, set: set)).frame(width: 158, height: 158).background { Image(uiImage: set.paper).resizable() })
                r.scale = 3
                try write(r.uiImage, "widget-look-\(name)-\(l)")
            }
        }
    }

    @MainActor func testAffirmations() throws {
        var a = Affirmations(own: [.init(text: "Mine")], hidden: [0])
        XCTAssertEqual(a.words.count, Affirmations.ready.count)
        XCTAssertEqual(a.words.prefix(2), ["Mine", Affirmations.ready[1]])
        let count = a.words.count
        Turn.start(Affirmations.key)
        XCTAssertEqual(a.now()?.words, "Mine")
        Turn.next(Affirmations.key, of: count, restarts: false)
        XCTAssertEqual(a.now()?.words, Affirmations.ready[1])
        for _ in 1..<count { Turn.next(Affirmations.key, of: count, restarts: false) }
        XCTAssertEqual(a.now()?.words, "Mine")
        // putting one away, or deleting one, leaves the one showing where it was
        XCTAssertEqual(Affirmations(hidden: [0]).place(after: a, 3), 2)
        XCTAssertEqual(Affirmations(own: a.own, hidden: [0, 1]).place(after: a, 1), 1)
        // the longest ready-made one still fits the smallest widget
        a = Affirmations(own: [.init(text: Affirmations.ready.max { $0.count < $1.count }!)])
        for l in [nil] + PageLook.allCases.map(Optional.some) {
            a.look = l?.rawValue
            for (f, w, h) in [(WidgetFamily.systemSmall, 158.0, 158.0), (.systemMedium, 338, 158)] {
                let r = ImageRenderer(content: AffirmationWidgetView(entry: AffirmationProvider.entry(a, .app, f, w), of: f).frame(width: w, height: h).background(l.map { Color(.sRGB, red: Double($0.ground.r), green: Double($0.ground.g), blue: Double($0.ground.b)) } ?? Theme.surface))
                r.scale = 3
                try write(r.uiImage, "widget-affirmation-\(l.map { "\($0)" } ?? "plain")-\(f == .systemSmall ? "small" : "medium")")
            }
        }
        // and the longest one of a person's own
        a = Affirmations(own: [.init(text: "When the evening gets loud and heavy I can put my phone down, breathe out slowly, and call the friend who always picks up")])
        for l in [PageLook.cut, .glow, .engraved] {
            a.look = l.rawValue
            let r = ImageRenderer(content: AffirmationWidgetView(entry: AffirmationProvider.entry(a, .app, .systemSmall, 158), of: .systemSmall).frame(width: 158, height: 158).background(.gray))
            r.scale = 3
            try write(r.uiImage, "widget-affirmation-long-\(l)")
        }
        a = Affirmations(hidden: Set(Affirmations.ready.indices))
        XCTAssertNil(a.now())
        Turn.start(Affirmations.key)
    }

    /// The files are in the app, and every pack's tools are found by name.
    func testMeditationsAreInTheApp() {
        XCTAssertTrue(Set(CopingCards.Meditation.all.map(\.id)).isSuperset(of: ["bay", "minarets", "jellyfish", "lake"]))
        XCTAssertEqual(CopingCards.Starter.all.map(\.tools.count), [4, 5, 3, 2, 0, 0], "a pack names a tool that isn't there")
    }

    /// The guide's hand really moves each toy: the water lights up, the tower leaves its place, and the sun goes across.
    @MainActor func testTheGuideMovesTheToys() async throws {
        for m in CopingCards.Meditation.all where !m.toy.isPainting {
            let play = CopingCards.ToyScreen.Play(), guide = CopingCards.Guide(), view = CopingCards.ToyUIView(m.toy, play)
            let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first), window = UIWindow(windowScene: scene)
            window.rootViewController = UIViewController()
            window.rootViewController?.view = view
            window.isHidden = false
            play.view = view
            defer { guide.stop(); view.end(); window.isHidden = true }
            try await Task.sleep(for: .seconds(6))
            try write(view.picture().map { UIImage(cgImage: $0) }, "toy-\(m.id)-before")
            let first = try XCTUnwrap(m.lines.firstIndex { $0.hand?.round != nil || $0.hand?.draw != nil || $0.hand?.tap != nil })
            let frames = view.frames
            guide.begin(m, at: first, with: play)
            for i in 1...4 {
                try await Task.sleep(for: .seconds(1))
                try write(view.picture().map { UIImage(cgImage: $0) }, "toy-\(m.id)-led-\(i)")
            }
            let told = "\(view.frames - frames) frames in 4 s, stood still \(view.stood) s at most, \(view.touches) touches"
            if let out = ProcessInfo.processInfo.environment["OUT"] { try told.write(toFile: out + "/toy-\(m.id).txt", atomically: true, encoding: .utf8) }
            XCTAssertGreaterThan(view.touches, 1, "the hand never touched \(m.id)")
            guard m.id == "jellyfish" else { continue }
            // the sun goes where the guide takes it, and still does after a while in another app
            guide.stop()
            for (to, n) in [(0.16, 1), (0.85, 2)] {
                view.guide(try JSONDecoder().decode(CopingCards.Meditation.Hand.self, from: Data("{\"draw\": [[\(to), 0.07]], \"over\": 1}".utf8)))
                try await Task.sleep(for: .seconds(2.5))
                let now = try XCTUnwrap(view.picture())
                try write(UIImage(cgImage: now), "toy-jellyfish-sun-\(n)")
                XCTAssertEqual(try sun(now), to, accuracy: 0.12, "the sun isn't where it was taken")
                if n == 1 {
                    for name in [UIApplication.didEnterBackgroundNotification, UIApplication.didBecomeActiveNotification] { NotificationCenter.default.post(name: name, object: nil) }
                }
            }
        }
    }

    /// How far across the lake's sun is: the middle of the brightest part of the sky.
    private func sun(_ picture: CGImage) throws -> Double {
        let w = 60, h = 130
        var dots = [UInt8](repeating: 0, count: w * h)
        let c = try XCTUnwrap(CGContext(data: &dots, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
        c.draw(picture, in: CGRect(x: 0, y: 0, width: w, height: h))
        let sky = (w * 6..<w * 11).map { (Int(dots[$0]), $0 % w) }, top = (sky.map(\.0).max() ?? 0) - 12, bright = sky.filter { $0.0 >= top }
        return Double(bright.map(\.1).reduce(0, +)) / Double(max(1, bright.count)) / Double(w)
    }

    /// A painting opens on Paint by Moonlight's canvas, the guide fills it a breath at a time, in time to finish every
    /// number, and the person can paint too.
    @MainActor func testTheGuidePaints() async throws {
        for m in CopingCards.Meditation.all where m.toy.isPainting {
            let file = try XCTUnwrap(Bundle.main.url(forResource: m.toy.id, withExtension: "pbnt")), opened = await MoonlightPainting.open(file, shows: m.toy.shows), painting = try XCTUnwrap(opened)
            var left = Dictionary(uniqueKeysWithValues: painting.paints.map { ($0.id, painting.left($0.id)) })
            for p in m.lines.compactMap(\.paint) { left[p.number, default: 0] -= p.each * p.breaths }
            XCTAssertEqual(left.filter { $0.value > 0 }, [:], "the guide runs out of breaths before these numbers are full")
            let play = CopingCards.ToyScreen.Play(), guide = CopingCards.Guide()
            play.painting = painting
            let first = try XCTUnwrap(m.lines.firstIndex { $0.paint != nil }), paint = try XCTUnwrap(m.lines[first].paint), whole = painting.left(paint.number)
            guide.begin(m, at: first, with: play)
            try await Task.sleep(for: .seconds(paint.after + 1.5))
            XCTAssertEqual(painting.number, paint.number)
            XCTAssertLessThan(painting.left(paint.number), whole)
            XCTAssertFalse(painting.isComplete)
            guide.stop()
            painting.finish()
            XCTAssertTrue(painting.isComplete)
            painting.begin(led: false)
            XCTAssertFalse(painting.isStarted)
            XCTAssertEqual(painting.number, 1)
        }
    }

    func testATapTurnsToTheNextAndExercisesStartOver() {
        let key = UUID().uuidString, now = Date.now
        XCTAssertEqual(Turn.at(key, restarts: false, now), 0)
        Turn.next(key, of: 3, restarts: false, now)
        Turn.next(key, of: 3, restarts: false, now)
        XCTAssertEqual(Turn.at(key, restarts: false, now), 2)
        XCTAssertEqual(Turn.at(key, restarts: true, now.addingTimeInterval(60)), 2)
        XCTAssertEqual(Turn.at(key, restarts: true, now.addingTimeInterval(Turn.rest + 1)), 0)
        XCTAssertEqual(Turn.at(key, restarts: false, now.addingTimeInterval(Turn.rest + 1)), 2)
        Turn.next(key, of: 3, restarts: false, now)
        XCTAssertEqual(Turn.at(key, restarts: false, now), 0)
    }

    func testBreathingGoesAroundTheBox() {
        XCTAssertEqual(Breath(after: 0, side: 4).left, 4)
        XCTAssertEqual(Breath(after: 3.5, side: 4).left, 1)
        XCTAssertEqual(Breath(after: 4, side: 4).side, 1)
        XCTAssertEqual(Breath(after: 9, side: 4).side, 2)
        XCTAssertEqual(Breath(after: 9, side: 4).along, 0.25, accuracy: 1e-9)
        XCTAssertEqual(Breath(after: 16, side: 4).rounds, 1)
        XCTAssertEqual(Breath(after: 16, side: 4).side, 0)
        XCTAssertEqual(Breath(after: 6, side: 4).full, 1)
    }

    /// Ready-made packs hold real pages, and one put away stays away until asked back.
    @MainActor func testStarters() {
        XCTAssertEqual(Set(Starter.all.map(\.id)).count, Starter.all.count)
        for s in Starter.all { XCTAssertFalse(s.pages.isEmpty); for h in s.pages { XCTAssertEqual(CopingCards.Template.find(h.id)?.title, h.title) } }
        let library = Library()
        library.restoreStarters()
        library.hide(Starter.all[1])
        XCTAssertFalse(Library().starters.contains { $0.id == Starter.all[1].id })
        library.restoreStarters()
        XCTAssertEqual(Library().starters.count, Starter.all.count)
    }

    /// The sleep sounds are steady, never harsh, and go quiet when told.
    func testSounds() {
        for i in Sound.allCases.indices {
            let m = NoiseMaker()
            m.want = i
            m.loud = 1
            var top: Float = 0, sum: Float = 0
            for _ in 0..<480_000 { let (l, r) = m.next(48000); top = max(top, abs(l), abs(r)); sum += l * l }
            XCTAssertLessThan(top, 0.95, Sound.allCases[i].rawValue)
            XCTAssertGreaterThan((sum / 480_000).squareRoot(), 0.03, Sound.allCases[i].rawValue)
            m.loud = 0
            for _ in 0..<96000 { _ = m.next(48000) }
            XCTAssertEqual(m.next(48000).0, 0)
        }
    }

    /// Every look on a short page and on the fullest one: each still prints on a single sheet.
    @MainActor func testEveryLookFillsItsPages() throws {
        XCTAssertEqual(Set(CopingCards.PageLook.allCases.map(\.number)).count, CopingCards.PageLook.allCases.count)
        XCTAssertNil(CopingCards.Handout(title: "From a newer app", look: "Something else").style)
        for l in CopingCards.PageLook.allCases {
            let all = CopingCards.Template.pages(in: l)
            XCTAssertEqual(CopingCards.Template.find(all[2].id)?.look, l.rawValue)
            for h in all {
                let data = NSMutableData()
                var box = CGRect(origin: .zero, size: Press.paper)
                let c = try XCTUnwrap(CGContext(consumer: XCTUnwrap(CGDataConsumer(data: data as CFMutableData)), mediaBox: &box, nil))
                Press.print(h, into: c)
                c.closePDF()
                let pdf = try XCTUnwrap(CGPDFDocument(XCTUnwrap(CGDataProvider(data: data as CFData))))
                XCTAssertEqual(pdf.numberOfPages, 1, "\(l.rawValue), \(h.name)")
                guard h.title == "Thought record" || h.title == "Box breathing" else { continue }
                let page = try XCTUnwrap(pdf.page(at: 1))
                try write(UIGraphicsImageRenderer(bounds: box).image { r in
                    UIColor.white.setFill()
                    r.fill(box)
                    r.cgContext.translateBy(x: 0, y: box.height)
                    r.cgContext.scaleBy(x: 1, y: -1)
                    r.cgContext.drawPDFPage(page)
                }, "look-page-\(l)-\(h.title.prefix(3))")
            }
            try write(XCTUnwrap(Press.picture(all[4], scale: 2)), "look-phone-\(l)")
            try write(XCTUnwrap(Press.picture(all[10], scale: 2)), "look-both-\(l)")
            try write(XCTUnwrap(Press.picture(all[6], scale: 2)), "look-control-\(l)")
            try write(XCTUnwrap(Press.picture(all[7], scale: 2)), "look-checkin-\(l)")
            let card = try XCTUnwrap(CopingCards.Press.card(all[0]))
            XCTAssertTrue(card.fits, l.rawValue)
            try write(card.image, "look-card-\(l)")
            let kit = try XCTUnwrap(Pixels(card.image, long: 3000)).self
            try write(Kit(card: kit, leaving: []).widget(.card, .small, Style()).image, "look-widget-\(l)")
        }
    }

    /// Words can be read on everything a look puts behind them, on a screen and on paper.
    func testEveryLookCanBeRead() {
        func bright(_ t: Tint) -> Double {
            func line(_ v: Float) -> Double { let v = Double(v); return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            return 0.2126 * line(t.r) + 0.7152 * line(t.g) + 0.0722 * line(t.b)
        }
        func apart(_ a: Tint, _ b: Tint) -> Double { let x = bright(a), y = bright(b); return (max(x, y) + 0.05) / (min(x, y) + 0.05) }
        for l in CopingCards.PageLook.allCases {
            for d in [l.dyes(), l.dyes(printed: true)] {
                XCTAssertGreaterThan(apart(d.ink, d.paper), 7, l.rawValue)
                XCTAssertGreaterThan(apart(d.accent, d.paper), 3.9, l.rawValue)
                for i in 0..<5 where l.solid { let b = l.behind(title: false, i, d); XCTAssertGreaterThan(apart(d.on(b), b), 4, "\(l.rawValue) \(i)") }
            }
        }
    }

    /// Every template, as the page that prints and the picture that is sent.
    @MainActor func testEveryTemplateFillsItsPages() throws {
        for t in Template.allCases {
            let h = t.handout, data = NSMutableData()
            var box = CGRect(origin: .zero, size: Press.paper)
            let c = try XCTUnwrap(CGContext(consumer: XCTUnwrap(CGDataConsumer(data: data as CFMutableData)), mediaBox: &box, nil))
            Press.print(h, into: c)
            c.closePDF()
            let pdf = try XCTUnwrap(CGPDFDocument(XCTUnwrap(CGDataProvider(data: data as CFData))))
            XCTAssertEqual(pdf.numberOfPages, 1, h.name)
            let page = try XCTUnwrap(pdf.page(at: 1))
            try write(UIGraphicsImageRenderer(bounds: box).image { r in
                UIColor.white.setFill()
                r.fill(box)
                r.cgContext.translateBy(x: 0, y: box.height)
                r.cgContext.scaleBy(x: 1, y: -1)
                r.cgContext.drawPDFPage(page)
            }, "page-\(t.rawValue)")
            try write(XCTUnwrap(Press.picture(h, scale: 2)), "phone-\(t.rawValue)")
        }
    }

    /// Every diagram, and what the tools can do to a page, as it is sent.
    @MainActor func testTheDesignToolsDraw() throws {
        typealias Block = CopingCards.Block
        let inside = CGRect(x: 0, y: 0, width: 1, height: 2)
        var all = CopingCards.Handout(title: "Diagrams")
        for d in CopingCards.Diagram.allCases {
            for n in d.parts ?? d.start...d.start {
                let page = CGRect(x: 0, y: 0, width: 1, height: d.height(n))
                for slot in d.slots(n) { XCTAssertTrue(page.contains(slot.box) && inside.contains(slot.box), "\(d) \(n) \(slot.box)") }
            }
            all.blocks.append(.diagram(d, d.slots(d.start).map(\.hint)))
        }
        try write(XCTUnwrap(CopingCards.Press.picture(all, scale: 1.5)), "phone-diagrams")
        XCTAssertLessThan(CopingCards.Diagram.size("a much longer thought than fits", in: CGSize(width: 60, height: 40), base: 17), 17)

        var h = CopingCards.Handout(title: "Made from scratch")
        h.text = "Avenir"
        h.titleFace = "Didot"
        h.color = CardKit.Tint(0.38, 0.22, 0.60)
        h.centered = true
        var big = Block(kind: .words, text: "Big, bold and in the middle")
        big.size = 1.5; big.bold = true; big.align = .center
        var tint = Block(kind: .words, text: "A thought worth keeping, on a tint, in its own color and font.")
        tint.frame = .tint; tint.color = CardKit.Tint(0.10, 0.42, 0.47); tint.face = "Noteworthy"
        var taped = Block(kind: .bullets, items: ["Taped down", "Like a card"])
        taped.frame = .tape
        var lined = Block.diagram(.venn, ["Me", "You", "", "Us"])
        lined.frame = .line
        var dots = Block.blank(.divider)
        dots.mark = .dots
        h.blocks = [.blank(.blanks), big, tint, dots, Block(kind: .numbers, items: ["First", "Then"]), taped, .blank(.space), lined]
        try write(XCTUnwrap(CopingCards.Press.picture(h, scale: 2)), "phone-scratch")
        let back = try JSONDecoder().decode(CopingCards.Handout.self, from: JSONEncoder().encode(h))
        XCTAssertEqual(back.blocks, h.blocks)
        XCTAssertEqual(back.text, "Avenir")
        h.text = "Soft"
        XCTAssertNil(h.face)
        XCTAssertEqual(h.letters, .rounded)
    }

    /// The moon's light is as much of it as is said.
    func testTheMoonFills() {
        let box = CGRect(x: 0, y: 0, width: 100, height: 100)
        XCTAssertTrue(MoonPhase(full: 0).path(in: box).isEmpty)
        for full in [0.25, 0.5, 0.75, 1] {
            let moon = MoonPhase(full: full).path(in: box).cgPath
            var lit = 0, all = 0
            for x in stride(from: 1.0, to: 100, by: 2) { for y in stride(from: 1.0, to: 100, by: 2) where hypot(x - 50, y - 50) < 50 { all += 1; if moon.contains(CGPoint(x: x, y: y)) { lit += 1 } } }
            XCTAssertEqual(Double(lit) / Double(all), full, accuracy: 0.03)
        }
    }

    /// Handouts kept by the first build, before there were fonts and styles to choose.
    func testAnOlderHandoutStillOpens() throws {
        let old = #"{"id":"7E3A115C-204B-4D90-8F61-0000000000AA","title":"Old","letters":"Plain","large":false,"tape":"waves","made":0,"changed":0,"blocks":[{"id":"7E3A115C-204B-4D90-8F61-0000000000AB","kind":"Text","text":"Hi","items":[],"names":[],"rows":0,"width":1}]}"#
        let h = try JSONDecoder().decode(CopingCards.Handout.self, from: Data(old.utf8))
        XCTAssertEqual(h.text, "Plain")
        XCTAssertEqual(h.blocks.first?.text, "Hi")
        XCTAssertEqual(h.tape, .waves)
        XCTAssertEqual(try JSONDecoder().decode(CopingCards.Handout.self, from: Data(old.replacingOccurrences(of: "Plain", with: "Book").utf8)).text, "Book")
        // and one from a newer build than this
        let newer = old.replacingOccurrences(of: "waves", with: "comets")
        XCTAssertEqual(try JSONDecoder().decode(CopingCards.Handout.self, from: Data(newer.utf8)).tape, .moonlight)
    }

    @MainActor func testAvenirComesInItsWeights() throws {
        XCTAssertTrue(CopingCards.Faces.picks.contains("Avenir"))
        let plain = try XCTUnwrap(CopingCards.Faces.member("Avenir", .regular, false)), bold = try XCTUnwrap(CopingCards.Faces.member("Avenir", .bold, false)), slanted = try XCTUnwrap(CopingCards.Faces.member("Avenir", .regular, true))
        print("fonts: \(plain), \(bold), \(slanted)")
        XCTAssertEqual(Set([plain, bold, slanted]).count, 3)
        XCTAssertNil(CopingCards.Faces.member("Not A Font", .regular, false))
    }

    /// Every weight the app's words ask for is a font the iPhone has, and a new page starts in it.
    @MainActor func testTheAppsLettersAreAvenir() {
        for weight in [Font.Weight.regular, .medium, .semibold, .bold, .heavy, .black] {
            XCTAssertEqual(UIFont(name: Lettering.name(weight), size: 17)?.familyName, "Avenir")
        }
        XCTAssertEqual(CopingCards.Handout().text, "Avenir")
        XCTAssertEqual(CopingCards.Handout().wearing(.ink).wearing(nil).text, "Avenir")
    }

    @MainActor func testALongHandoutRunsOntoMorePages() throws {
        var h = Handout(title: "Long")
        h.blocks = (0..<30).map { Block(kind: .lines, text: "Question \($0)", rows: 3) }
        let data = NSMutableData()
        var box = CGRect(origin: .zero, size: Press.paper)
        let c = try XCTUnwrap(CGContext(consumer: XCTUnwrap(CGDataConsumer(data: data as CFMutableData)), mediaBox: &box, nil))
        Press.print(h, into: c)
        c.closePDF()
        XCTAssertGreaterThan(try XCTUnwrap(CGPDFDocument(XCTUnwrap(CGDataProvider(data: data as CFData)))).numberOfPages, 2)
    }

    /// What is written in a page's blanks stays with them, and a page from before blanks could be typed in still opens.
    func testBlanksAreFilledInOneAfterAnother() throws {
        var h = CopingCards.Template.copingCard.handout
        XCTAssertEqual(h.blocks.map(\.blanks), [[0], [0], [], [0, 1, 2], [0]])
        h.blocks[0][answer: 0] = "A loud room"
        h.blocks[3].items[1] = "Step outside"
        let back = try JSONDecoder().decode(CopingCards.Handout.self, from: JSONEncoder().encode(h))
        XCTAssertEqual(back, h)
        XCTAssertEqual(back.blocks.map(\.blanks), [[], [0], [], [0, 2], [0]])
        h.blocks[0][answer: 0] = ""
        XCTAssertNil(h.blocks[0].answers)

        var t = Block(kind: .table, items: ["Day", "Plan", "Mood"], names: ["Mon", "Tue"], rows: 2)
        XCTAssertEqual(t.blanks, [1, 2, 6, 7])
        t[answer: 6] = "Walk"
        t[answer: 2] = "4"
        t.rows = 1
        XCTAssertEqual(t.tidied.said, ["", "Day", "Plan", "Mood", "Mon", "Tue", "", "", "4", "", "", "", ""])
    }

    /// Writing on the lines never makes the page shorter, and a long answer makes room for itself.
    @MainActor func testAnswersSitOnTheirLines() throws {
        func tall(_ words: String) throws -> CGFloat {
            var h = CopingCards.Handout(title: "T", blocks: [Block(kind: .lines, text: "Q", rows: 2)])
            h.blocks[0][answer: 0] = words
            return try XCTUnwrap(Press.picture(h, scale: 1)).size.height
        }
        let empty = try tall(""), one = try tall("Short"), many = try tall(String(repeating: "a longer answer ", count: 20))
        XCTAssertEqual(empty, one, accuracy: 1)
        XCTAssertGreaterThan(many, one + 60)
    }

    /// The last row of a page's picture is paper, not what was left over of a pixel.
    @MainActor func testAPageEndsInPaper() throws {
        for t in CopingCards.Template.pages {
            let whole = try XCTUnwrap(Press.picture(t, scale: 1)?.cgImage), foot = try XCTUnwrap(whole.cropping(to: CGRect(x: 10, y: whole.height - 1, width: 1, height: 1)))
            let c = try XCTUnwrap(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            c.draw(foot, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            XCTAssertGreaterThan(try XCTUnwrap(c.data).load(as: UInt8.self), 240, t.name)
        }
    }

    func testEveryTemplateHasItsPlace() {
        // each has an id of its own that never changes, since favorites remember it
        XCTAssertEqual(Set(CopingCards.Template.pages.map(\.id)).count, CopingCards.Template.allCases.count)
        XCTAssertEqual(CopingCards.Template.pages[0].id.uuidString, "7E3A115C-204B-4D90-8F61-000000000001")
        XCTAssertEqual(CopingCards.Template.pages.count, CopingCards.Template.allCases.count)
        XCTAssertEqual(Set(CopingCards.Template.pages.map(\.sort)), Set(CopingCards.Genre.allCases))
    }

    /// A new card is named by its biggest writing, and found by any of it.
    @MainActor func testACardIsReadAndNamed() async throws {
        typealias Line = CopingCards.Reading.Line
        XCTAssertEqual(CopingCards.Reading.title([Line(text: "in for four", sure: 1, tall: 0.05), Line(text: "BOX BREATHING", sure: 0.9, tall: 0.1), Line(text: "~~~", sure: 1, tall: 0.4), Line(text: "smudge", sure: 0.2, tall: 0.5)]), "Box breathing")
        XCTAssertEqual(CopingCards.Reading.title([]), "")
        let library = CopingCards.Library(), before = Set(library.cards.map(\.id))
        let added = await library.add(try sample().image)
        XCTAssertEqual(added, .kept)
        let id = try XCTUnwrap(library.cards.first { !before.contains($0.id) }).id
        await library.readWords(id)
        let card = try XCTUnwrap(library[id])
        print("read: \(card.words ?? "nothing") / named: \(card.name)")
        XCTAssertTrue(try XCTUnwrap(card.words).localizedStandardContains("breath"))
        XCTAssertFalse(card.name.isEmpty)
        await library.delete(card)
    }

    func testACodeOpensOnlyOurCards() {
        XCTAssertEqual(CopingCards.Online.card(in: "https://cards.beauregardhotel.org/abcde23456"), .init(site: .cards, id: "abcde23456"))
        XCTAssertEqual(CopingCards.Online.card(in: "https://paulbordjadze.com/cards/abcde23456"), .init(site: .first, id: "abcde23456"))
        // a card stays where its printed codes say; a new one goes to the new place
        XCTAssertEqual(CopingCards.Online.Site(of: .init(id: "abcde23456", url: URL(string: "https://paulbordjadze.com/cards/abcde23456")!)), .first)
        XCTAssertEqual(CopingCards.Online.Site(of: .init(id: "abcde23456", url: URL(string: "https://cards.beauregardhotel.org/abcde23456")!)), .cards)
        XCTAssertEqual(CopingCards.Online.Site(of: nil), .cards)
        for no in ["https://paulbordjadze.com/cards/", "https://paulbordjadze.com/abcde23456", "https://cards.beauregardhotel.org/cards/abcde23456", "https://cards.beauregardhotel.org/", "http://paulbordjadze.com/cards/abcde23456", "https://paulbordjadze.com.evil.example/cards/abcde23456", "https://evil.example/?https://paulbordjadze.com/cards/abcde23456", "hello"] {
            XCTAssertNil(CopingCards.Online.card(in: no), no)
        }
        XCTAssertEqual(CopingCards.Online.name(in: "<title>Tea &amp; &quot;quiet&quot;</title>"), "Tea & \"quiet\"")
        XCTAssertEqual(CopingCards.Online.name(in: "<title>Card</title>"), "")
    }

    /// A card typed in the app is a card to everything else, and the two go together.
    @MainActor func testATypedCardIsACard() async throws {
        let library = CopingCards.Library()
        var h = CopingCards.Template.copingCard.page
        h.title = "Name five things"
        library.keep(h)
        let page = CopingCards.Client.Page.handout(h.id)
        await library.settle([page])
        let card = try XCTUnwrap(library[h.id])
        XCTAssertEqual(card.typed, true)
        XCTAssertNil(card.long)
        XCTAssertEqual(card.title, "Name five things")
        XCTAssertTrue(try XCTUnwrap(card.words).contains("Name five things"))
        XCTAssertFalse(library.scanned.contains { $0.id == h.id })
        XCTAssertFalse(library.sheets.contains { $0.id == h.id })
        XCTAssertEqual(library.page(h.id), page)
        // a widget turning through the favorites has it, and its look survives new words
        library.favor(page)
        XCTAssertTrue(try XCTUnwrap(CopingCards.CardSet.all().first { $0.id == CopingCards.CardSet.favorites }).cards.contains(h.id))
        XCTAssertNotNil(CopingCards.Studio.kit(card))
        var styled = card
        styled.style.layout = .scattered
        library.keep(styled)
        h.title = "Name four things"
        library.keep(h)
        await library.settle([page])
        XCTAssertEqual(library[h.id]?.title, "Name four things")
        XCTAssertEqual(library[h.id]?.style.layout, .scattered)
        // no longer a card, then one again, then gone
        h.material = nil
        library.keep(h)
        for _ in 0..<100 where library[h.id] != nil { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertNil(library[h.id])
        XCTAssertNotNil(library.handout(h.id))
        h.material = .cards
        library.keep(h)
        await library.settle([page])
        await library.delete(try XCTUnwrap(library[h.id]))
        XCTAssertNil(library[h.id])
        XCTAssertNil(library.handout(h.id))
        XCTAssertFalse(library.favorites.contains(page))
        XCTAssertFalse(CopingCards.Shelf.cards().contains { $0.id == h.id })
    }

    @MainActor func testOnlyWhatFitsIsCalledACard() throws {
        var h = CopingCards.Template.copingCard.page
        let short = try XCTUnwrap(CopingCards.Press.card(h))
        XCTAssertTrue(short.fits)
        XCTAssertEqual(Double(max(short.image.size.width, short.image.size.height) / min(short.image.size.width, short.image.size.height)), 5.0 / 3, accuracy: 0.02)
        h.blocks = (0..<60).map { _ in CopingCards.Block(kind: .words, text: "A line that goes on for a while, as a page of reading does, and then a little further.") }
        XCTAssertFalse(try XCTUnwrap(CopingCards.Press.card(h)).fits)
    }

    /// What the first TestFlight build wrote still opens, with its typed card becoming a card.
    @MainActor func testWhatWasKeptBeforeStillOpens() async throws {
        var h = CopingCards.Template.copingCard.page
        let coded = try JSONEncoder().encode(h)
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: coded) as? [String: Any])
        for later in ["face", "titleFace", "color", "centered"] { old[later] = nil }
        h = try JSONDecoder().decode(CopingCards.Handout.self, from: JSONSerialization.data(withJSONObject: old))
        let card = CopingCards.SavedCard(name: "Old", front: .init(quad: CopingCards.Art.whole, size: .threeByFive, upright: true))
        var was = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(card)) as? [String: Any])
        for later in ["typed", "long", "words"] { was[later] = nil }
        XCTAssertEqual(try JSONDecoder().decode(CopingCards.SavedCard.self, from: JSONSerialization.data(withJSONObject: was)).id, card.id)
        // on the phone as that build left it: a handout in a pack and a client's set, with no card beside it
        let page = CopingCards.Client.Page.handout(h.id), pack = CopingCards.Pack(name: "Old pack", pages: [page]), client = CopingCards.Client(name: "O.", pages: [page])
        var all: [CopingCards.Handout] = CopingCards.Papers.read("handouts")
        let before = (handouts: all, packs: CopingCards.Papers.read("packs") as [CopingCards.Pack], clients: CopingCards.Papers.read("clients") as [CopingCards.Client])
        all.insert(h, at: 0)
        try CopingCards.Papers.write(all, "handouts")
        try CopingCards.Papers.write(before.packs + [pack], "packs")
        try CopingCards.Papers.write(before.clients + [client], "clients")
        let library = CopingCards.Library()
        XCTAssertNil(library[h.id])
        await library.pressTheRest()
        XCTAssertEqual(library[h.id]?.typed, true)
        XCTAssertEqual(library.pack(pack.id)?.pages, [page])
        XCTAssertEqual(library.cards(in: library.pack(pack.id)?.pages ?? []).map(\.id), [h.id])
        XCTAssertEqual(library.client(client.id)?.pages, [page])
        await library.delete(try XCTUnwrap(library[h.id]))
        library.delete(pack)
        library.delete(client)
    }

    /// What a therapist sends opens on a client's phone as cards of their own, ready to dress it.
    @MainActor func testAParcelArrivesWhole() async throws {
        let library = CopingCards.Library(), photo = try sample(), s = CopingCards.Studio.find(photo).scan, clean = CopingCards.Studio.clean(CopingCards.Studio.straighten(photo, s), s)
        let card = CopingCards.SavedCard(name: "Box breathing", front: s)
        let kept = await library.keep(card, .front, photo: photo.image, clean: clean)
        XCTAssertTrue(kept)
        var h = CopingCards.Template.senses.handout
        h.dress = card.id
        library.keep(h)
        let url = try XCTUnwrap(CopingCards.Parcel([.handout(h.id)], library, pack: CopingCards.Pack(name: "Calm", pages: [.handout(h.id)])).write(named: "Test"))
        let parcel = try XCTUnwrap(CopingCards.Parcel.read(url))
        XCTAssertEqual(parcel.cards.count, 1)
        let before = Set(library.cards.map(\.id)), added = await library.add(parcel)
        XCTAssertTrue(added)
        let new = try XCTUnwrap(library.cards.first { !before.contains($0.id) }), page = try XCTUnwrap(library.handouts.first)
        XCTAssertEqual(new.name, "Box breathing")
        XCTAssertEqual(page.dress, new.id)
        XCTAssertNotEqual(page.id, h.id)
        // the pack it was sent as comes too, pointing at what arrived
        let pack = try XCTUnwrap(library.packs.last)
        XCTAssertEqual(pack.name, "Calm")
        XCTAssertEqual(pack.pages, [.handout(page.id)])
        library.favor(.handout(page.id))
        XCTAssertEqual(library.favorites.first, .handout(page.id))
        library.delete(pack)
        XCTAssertNotNil(library.handout(page.id))
        XCTAssertNotNil(CopingCards.Studio.kit(new))
        let picture = try XCTUnwrap(Pixels(XCTUnwrap(UIImage(contentsOfFile: CopingCards.Shelf.clean(new.id, .front).path)), long: 3600))
        XCTAssertEqual(picture.width, clean.width)
        for c in [card, new] { await library.delete(c) }
        for x in [h, page] { library.delete(x) }
        XCTAssertFalse(library.favorites.contains(.handout(page.id)))
        XCTAssertNil(CopingCards.Parcel.read(try XCTUnwrap(Bundle.main.url(forResource: "Sample", withExtension: "jpg"))))
    }
    /// A ready-made pack is sent and printed without being in the library.
    @MainActor func testAReadyMadePackCanBeSent() throws {
        let library = CopingCards.Library(), s = Starter.all[0], pages = s.pages.map { CopingCards.Client.Page.handout($0.id) }
        XCTAssertEqual(Press.pictures(pages, library).count, pages.count)
        let pdf = try XCTUnwrap(PDFDocument(url: XCTUnwrap(Press.pdf(pages, named: s.name, library))))
        XCTAssertGreaterThanOrEqual(pdf.pageCount, pages.count)
        XCTAssertEqual(CopingCards.Parcel(pages, library).handouts.map(\.title), s.pages.map(\.title))
    }

    /// Filling in writes on a copy, and only what asks for writing offers it.
    @MainActor func testFillingInLeavesTheBlank() {
        let blank = CopingCards.Template.thoughts.page, mine = blank.toFill()
        XCTAssertNotEqual(blank.id, mine.id)
        XCTAssertEqual(mine.filling, true)
        XCTAssertNil(blank.filling)
        XCTAssertEqual(mine.title, blank.title)
        XCTAssertTrue(blank.fillable)
        XCTAssertFalse(CopingCards.Template.breathing.page.fillable)
    }
}
