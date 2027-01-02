import CardKit
import PhotosUI
import SwiftUI

/// From a photo to a clean card: check the corners, then choose how it looks. Also reopens a saved side.
struct ScanView: View {
    @Environment(Library.self) private var library
    let photo: UIImage
    /// The card this belongs to when it already exists, and which side.
    var card: SavedCard?
    var side = Side.front
    var done: (UUID?) -> Void

    @State private var pixels: Pixels?
    @State private var scan: Scanned?
    @State private var flat: Pixels?
    @State private var clean: Pixels?
    @State private var shown: UIImage?
    @State private var corners = false
    /// The photo in use, once art mode has put several together.
    @State private var joined: UIImage?
    @State private var art = Art()
    @State private var taking: Art.Step?
    @State private var picking = false
    @State private var picked: PhotosPickerItem?
    @State private var told: String?
    @State private var saving = false

    /// What the straightened card depends on; the look alone doesn't need it again.
    private struct Shape: Equatable { var quad: [Point]; var size: CardSize; var upright: Bool; var turn: Int }
    /// Everything the picture on screen depends on. `round` goes up when art mode puts a new photo in place.
    private struct Drawn: Equatable { var scan: Scanned?; var corners: Bool; var round: Int }
    @State private var round = 0
    private var shape: Shape? { scan.map { Shape(quad: $0.quad, size: $0.size, upright: $0.upright, turn: $0.turn) } }

    var body: some View {
        NavigationStack {
            Group {
                if let binding = Binding($scan) {
                    if corners { CornerView(photo: joined ?? photo, quad: binding.quad).padding() } else { look(binding) }
                } else {
                    MoonWait(words: "Finding the card").frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(Theme.paper)
            .navigationTitle(corners ? "Drag the corners" : side == .front ? "Clean up" : "Back of the card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { if !corners { Button("Cancel") { done(nil) }.disabled(saving) } }
                ToolbarItem(placement: .confirmationAction) {
                    if saving { ProgressView() } else if corners { Button("Done") { settleCorners() } } else { Button("Save") { save() }.disabled(clean == nil || saving || art.busy) }
                }
            }
        }
        .interactiveDismissDisabled()
        .fullScreenCover(item: $taking) { step in Camera { p in taking = nil; if let p { Task { await add(p, step) } } }.ignoresSafeArea() }
        .photosPicker(isPresented: $picking, selection: $picked, matching: .images)
        .onChange(of: picked) { _, item in
            guard let item, let step = art.step else { return }
            picked = nil
            Task { if let d = try? await item.loadTransferable(type: Data.self), let p = UIImage(data: d) { await add(p, step) } else { told = "That photo couldn't be opened." } }
        }
        .alert(told ?? "", isPresented: Binding { told != nil } set: { if !$0 { told = nil } }) {}
        .task { await open() }
        .task(id: Drawn(scan: scan, corners: corners, round: round)) { await redraw() }
    }

    private func look(_ s: Binding<Scanned>) -> some View {
        VStack(spacing: 0) {
            ZStack {
                if let shown { Image(uiImage: shown).resizable().scaledToFit().clipShape(.rect(cornerRadius: 10)).shadow(color: .black.opacity(0.2), radius: 8, y: 3) } else { MoonWait() }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding()
            .accessibilityLabel("The cleaned card")
            Form {
                Section(named: "Look") {
                    Picker("Look", selection: s.look) { Text("Natural").tag(Look.photo); Text("Crisp").tag(Look.clean); Text("Flat").tag(Look.graphic); Text("Ink").tag(Look.ink) }.pickerStyle(.segmented)
                }
                Section(named: "Paper") {
                    Picker("Paper", selection: s.paper) { Text("White").tag(Paper.white); Text("Cream").tag(Paper.cream); Text("Original").tag(Paper.own) }.pickerStyle(.segmented).disabled(s.wrappedValue.unruled)
                    DisclosureGroup("Adjust") {
                        LabeledContent("Brightness") { Slider(value: s.bright, in: -1...1).accessibilityLabel("Brightness") }
                        LabeledContent("Color") { Slider(value: s.colour, in: -1...1).accessibilityLabel("Color") }
                        Toggle("Erase printed lines", isOn: s.unruled)
                    }
                }
                Section {
                    artButton(.shine, art.shots.count < 2 ? "Take out shine" : "Take out more shine", "sparkles")
                    // once put together and saved, the blank sheet's place is no longer known
                    if !(art.shots.isEmpty && s.wrappedValue.quad == Art.whole) { artButton(.blank, s.wrappedValue.evened ? "Even the light again" : "Even the light", "sun.max") }
                } header: { Text("For paintings, foil and gems").font(.sectionName) } footer: {
                    Text("Shine: take the card again from a little to one side. Light: put a blank white sheet where the card is and take that, from the same place.").font(.app(.footnote))
                }
                .disabled(art.busy || clean == nil)
                Section {
                    Picker("Card size", selection: s.size) { ForEach(CardSize.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                    Button("Turn it", systemImage: "rotate.right") { s.wrappedValue.turn = (s.wrappedValue.turn + 1) % 4 }
                    Button("Fix the corners", systemImage: "crop") { corners = true }
                }
            }
            .scrollContentBackground(.hidden)
            .frame(height: 330)
        }
    }

    private func artButton(_ step: Art.Step, _ title: String, _ icon: String) -> some View {
        Menu {
            if Camera.ready { Button("Take a photo", systemImage: "camera") { taking = step } }
            Button("Choose a photo", systemImage: "photo") { art.step = step; picking = true }
        } label: {
            HStack { Label(title, systemImage: icon); Spacer(); if art.busy, art.step == step { MoonWait() } }
        }
    }

    /// Joins another photo to this one: the same card again, or a blank sheet in its place.
    private func add(_ photo: UIImage, _ step: Art.Step) async {
        guard let first = pixels, let s = scan, !art.busy else { return }
        art.busy = true
        art.step = step
        defer { art.busy = false }
        let before = art
        let made = await Studio.off { () -> (Art, Pixels)? in
            var work = before
            return work.join(photo, to: first, s, step) ? work.result.map { (work, $0) } : nil
        }
        guard let (now, result) = made else { told = "The card couldn't be found in that photo. Keep all four corners in view."; return }
        art = now
        // what was put together is the photo from here on, the card filling it
        joined = result.image
        pixels = result
        flat = nil
        guard var s = scan else { return }
        s.quad = Art.whole
        s.evened = now.blank != nil || s.evened
        scan = s
        round += 1
    }

    private func open() async {
        guard scan == nil else { return }
        let photo = photo
        guard let p = await Studio.off({ Pixels(photo, long: Studio.photoLong) }) else { library.problem = "That photo couldn't be opened."; done(nil); return }
        pixels = p
        if let old = side == .front ? card?.front : card?.back { scan = old; return }
        let found = await Studio.off { Studio.find(p) }
        scan = found.scan
        corners = !found.sure
    }

    private func settleCorners() {
        if let p = pixels, var s = scan {
            let g = Scan.guessSize(s.quad, width: p.width, height: p.height)
            s.size = g.size
            s.upright = g.upright
            scan = s
        }
        corners = false
    }

    @State private var made: Shape?

    private func redraw() async {
        guard !corners, let p = pixels, let s = scan else { return }
        clean = nil
        // a slider passes through many values on its way
        try? await Task.sleep(for: .milliseconds(90))
        if Task.isCancelled { return }
        if made != shape || flat == nil {
            let f = await Studio.off { Studio.straighten(p, s) }
            if Task.isCancelled { return }
            flat = f
            made = shape
        }
        guard let f = flat else { return }
        let (c, i) = await Studio.off { let c = Studio.clean(f, s); return (c, c.image) }
        if Task.isCancelled { return }
        clean = c
        shown = i
    }

    private func save() {
        guard let pixels, let scan else { return }
        saving = true
        var c = card ?? SavedCard(front: scan)
        // other pieces are lifted from another picture, so the old choice of them no longer fits
        if side == .front { if c.front != scan { c.leaving = [] }; c.front = scan } else { c.back = scan }
        Task {
            // chosen on a quick picture, kept in full detail
            let full = await Studio.off { Studio.clean(Studio.straighten(pixels, scan, full: true), scan) }
            if await library.keep(c, side, photo: joined ?? photo, clean: full) { done(c.id) } else {
                saving = false
                told = "This card couldn't be saved. Is the iPhone full?"
            }
        }
    }
}

/// Several photos of one card, put together: see CardKit's Art.swift for how.
struct Art: Sendable {
    enum Step: String, Identifiable, Sendable { case shine, blank; var id: String { rawValue } }
    /// The card filling its photo, just past the hair's breadth that straightening trims.
    static let whole = [(0.0, 0.0), (1.0, 0.0), (1.0, 1.0), (0.0, 1.0)].map { Point(($0.0 - 0.0075) / 0.985, ($0.1 - 0.0075) / 0.985) }

    private var quad: [Point] = []
    private var size = CardSize.threeByFive
    private var upright = false
    private var long = 0
    /// The card straightened from each photo, the first one first.
    private(set) var shots: [Pixels] = []
    private(set) var blank: Pixels?
    private(set) var result: Pixels?
    var busy = false
    var step: Step?

    /// False when the card can't be found in the new photo.
    mutating func join(_ photo: UIImage, to first: Pixels, _ s: Scanned, _ step: Step) -> Bool {
        if shots.isEmpty {
            quad = s.quad
            size = s.size
            upright = s.upright
            long = Scan.fullLong(quad, width: first.width, height: first.height)
            shots = [Scan.straighten(first, quad, size: size, long: long, upright: upright)]
        }
        guard let p = Pixels(photo, long: Studio.photoLong) else { return false }
        switch step {
        case .shine:
            guard let found = Scan.detect(p) else { return false }
            shots.append(Scan.straighten(p, found.quad, size: size, long: long, upright: upright))
        case .blank: blank = Scan.straighten(p, quad, size: size, long: long, upright: upright)
        }
        var out = Scan.withoutShine(shots)
        if let blank { out = Scan.evened(out, by: blank) }
        result = out
        return true
    }
}

/// The photo with four handles.
struct CornerView: View {
    let photo: UIImage
    @Binding var quad: [Point]
    @State private var held: (corner: Int, from: Point)?

    var body: some View {
        GeometryReader { g in
            let k = min(g.size.width / photo.size.width, g.size.height / photo.size.height), w = photo.size.width * k, h = photo.size.height * k
            ZStack(alignment: .topLeading) {
                Image(uiImage: photo).resizable()
                outline(w, h).fill(.white.opacity(0.12))
                outline(w, h).stroke(.white, lineWidth: 2).shadow(radius: 2)
                ForEach(0..<4, id: \.self) { i in
                    Circle().fill(.white.opacity(0.25)).overlay(Circle().stroke(.white, lineWidth: 3)).frame(width: 30, height: 30).shadow(radius: 3)
                        .frame(width: 56, height: 56).contentShape(.circle)
                        .position(x: quad[i].x * w, y: quad[i].y * h)
                        .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("photo")).onChanged { d in
                            if held?.corner != i { held = (i, quad[i]) }
                            guard let from = held?.from else { return }
                            quad[i] = Point(min(1, max(0, from.x + d.translation.width / w)), min(1, max(0, from.y + d.translation.height / h)))
                        }.onEnded { _ in held = nil })
                        .accessibilityLabel(["Top left", "Top right", "Bottom right", "Bottom left"][i] + " corner")
                }
                if let i = held?.corner { loupe(i, w, h) }
            }
            .coordinateSpace(.named("photo"))
            .frame(width: w, height: h)
            .position(x: g.size.width / 2, y: g.size.height / 2)
        }
    }

    private func outline(_ w: CGFloat, _ h: CGFloat) -> Path {
        Path { p in p.addLines(quad.map { CGPoint(x: $0.x * w, y: $0.y * h) }); p.closeSubpath() }
    }

    /// What is under the finger, larger, in the corner the finger isn't in.
    private func loupe(_ i: Int, _ w: CGFloat, _ h: CGFloat) -> some View {
        let size: CGFloat = 120, zoom: CGFloat = 3, x = quad[i].x * w, y = quad[i].y * h
        return Image(uiImage: photo).resizable().frame(width: w * zoom, height: h * zoom)
            .offset(x: size / 2 - x * zoom, y: size / 2 - y * zoom)
            .frame(width: size, height: size, alignment: .topLeading)
            .clipShape(.circle)
            .overlay { Circle().stroke(.white, lineWidth: 3) }
            .overlay { Image(systemName: "plus").font(.title2.weight(.light)).foregroundStyle(.white).shadow(radius: 1) }
            .position(x: x < w / 2 ? w - size / 2 - 8 : size / 2 + 8, y: y < h / 2 ? h - size / 2 - 8 : size / 2 + 8)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
