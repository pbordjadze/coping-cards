import CardKit
import Photos
import SwiftUI

/// Wallpapers, or widgets, made from one card.
struct DecorateView: View {
    @Environment(Library.self) private var library
    let id: UUID
    /// The widgets, or else the wallpapers.
    @State var widgets: Bool
    @State private var kit: Kit?
    @State private var failed = false
    @State private var style = Style()
    @State private var leaving: Set<Int> = []
    @State private var lock: UIImage?
    @State private var home: UIImage?
    @State private var faces: [(face: WidgetFace, image: UIImage)] = []
    @State private var told: String?
    @State private var saving = false
    /// The steps only the person can do, shown when it is time for them.
    @State private var next = false
    @State private var choosing = false
    @State private var wanted: Set<Spot> = [.lock, .home]

    init(id: UUID, widgets: Bool) { self.id = id; _widgets = State(initialValue: widgets) }

    private struct Choice: Equatable { var style: Style; var leaving: Set<Int>; var ready: Bool }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if failed { ContentUnavailableView("This card's photo couldn't be opened", systemImage: "photo.badge.exclamationmark") } else {
                    if widgets {
                        widgetFaces
                        if library[id]?.long == true { Text("There's a lot on this card, so its words will be small. The large widget reads best.").font(.app(.subheadline)).foregroundStyle(Theme.quiet) }
                    } else { phones }
                    if let kit {
                        choices(kit)
                        // the card whole uses none of them
                        if kit.hasPieces || !leaving.isEmpty, widgets || style.layout != .whole || !kit.hasPieces { DisclosureGroup(isExpanded: $choosing) { pieces(kit).padding(.top, 14) } label: { GridHeading(text: "Choose the pieces") }.tint(.primary) }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .background(Theme.paper)
        .foot { if kit != nil { main } }
        .sheet(isPresented: $next) {
            if widgets { StepsView(title: "Add the widget", steps: StepsView.widget("Card", "“\(library[id]?.title ?? "")”"), note: "To show only its words or pictures, tap Show in the same place. To turn through several cards with a tap, choose Pack instead of Card. For the Lock Screen, touch and hold it, then tap Customize.") } else {
                StepsView(title: "Saved. Now set it", steps: [wanted.count == 1 ? "Open Photos. Your wallpaper is the newest picture." : "Open Photos. Your wallpapers are the two newest pictures.", "Open one, tap Share, then Use as Wallpaper.", "Tap Add, and choose where it goes."], note: "iPhone keeps this last part for you to do.")
            }
        }
        .alert(told ?? "", isPresented: Binding { told != nil } set: { if !$0 { told = nil } }) {}
        .navigationTitle(widgets ? "Widget" : "Wallpaper")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Make", selection: $widgets.animation(.snappy)) { Text("Widget").tag(true); Text("Wallpaper").tag(false) }.pickerStyle(.segmented).frame(width: 220).disabled(saving)
            }
        }
        .task { await open() }
        .task(id: Choice(style: style, leaving: leaving, ready: kit != nil)) { await redraw() }
    }

    private enum Spot: CaseIterable { case lock, home }

    private var phones: some View {
        HStack(alignment: .top, spacing: 16) { phone(.lock, "Lock Screen", lock); phone(.home, "Home Screen", home) }
    }

    /// A tap leaves one out, so only the other is saved.
    private func phone(_ spot: Spot, _ name: String, _ picture: UIImage?) -> some View {
        let on = wanted.contains(spot)
        return Button { if on { if wanted.count > 1 { wanted.remove(spot) } } else { wanted.insert(spot) } } label: {
            VStack(spacing: 10) {
                Phone(picture: picture, clock: spot == .lock).opacity(on ? 1 : 0.4)
                Label(name, systemImage: on ? "checkmark.circle.fill" : "circle").font(.app(.subheadline, .semibold))
            }
        }
        .buttonStyle(Pressable())
        .accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
    }

    private func choices(_ kit: Kit) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if kit.hasPieces {
                // a widget's own settings say what of the card it shows
                if !widgets { Picker("Layout", selection: $style.layout) { Text("Whole card").tag(Style.Layout.whole); Text("Pieces").tag(Style.Layout.pieces); Text("Scattered").tag(Style.Layout.scattered) }.pickerStyle(.segmented) }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(Array(kit.backs.enumerated()), id: \.offset) { i, tint in
                            let own = i == 0 && (widgets || style.layout == .whole)
                            Button { style.back = tint } label: {
                                Circle().fill(own ? AnyShapeStyle(ownColours(kit)) : AnyShapeStyle(tint.color)).overlay { Circle().stroke(.secondary.opacity(0.4)) }.frame(width: 36, height: 36)
                                    .padding(4).overlay { if style.back == tint { Circle().stroke(.tint, lineWidth: 3) } }
                            }
                            .accessibilityLabel(own ? "The card's own colors" : "Background \(i + 1)")
                            .accessibilityAddTraits(style.back == tint ? .isSelected : [])
                        }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 2)
                }
                .padding(.horizontal, -16)
            }
        }
    }

    /// The first choice, white, lets the card's colours run together behind it.
    private func ownColours(_ kit: Kit) -> AngularGradient {
        let some = kit.lifted.colours.prefix(4).map(\.color)
        return AngularGradient(colors: some.isEmpty ? [.white] : some + [some[0]], center: .center)
    }

    @ViewBuilder private var main: some View {
        if widgets { Button { next = true } label: { MainLabel("How to add it") }.mainButton() } else {
            Button { Task { await saveWallpapers() } } label: { MainLabel(wanted.count == 1 ? "Save wallpaper" : "Save both wallpapers") }.mainButton().disabled(saving || lock == nil)
        }
    }

    private var widgetFaces: some View {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(faces, id: \.face) { w in
                        VStack(spacing: 8) {
                            Image(uiImage: w.image).resizable().scaledToFit().frame(height: 130).clipShape(.rect(cornerRadius: 20)).shadow(color: .black.opacity(0.12), radius: 4, y: 2)
                            Text(["card": "The whole card", "words": "Its words", "sticker": "Its pictures", "pattern": "Its pattern"][w.face.rawValue] ?? "").font(.app(.subheadline)).foregroundStyle(Theme.quiet)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.horizontal, 16).padding(.vertical, 4)
            }
            .padding(.horizontal, -16)
    }

    private func pieces(_ kit: Kit) -> some View {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 12)], spacing: 12) {
                ForEach(Array(kit.lifted.all.enumerated()), id: \.offset) { i, piece in
                    let out = leaving.contains(i)
                    Button { if out { leaving.remove(i) } else { leaving.insert(i) } } label: {
                        Thumbnail(piece: piece).padding(10).frame(maxWidth: .infinity).frame(height: 84).opacity(out ? 0.25 : 1)
                            .background(.white, in: .rect(cornerRadius: 14))
                            .overlay(alignment: .topTrailing) { Image(systemName: out ? "circle" : "checkmark.circle.fill").foregroundStyle(.tint).padding(6) }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Piece \(i + 1), \(["ink": "lettering", "row": "a row", "sticker": "a cut-out", "texture": "a pattern"][piece.kind.rawValue] ?? "")")
                    .accessibilityAddTraits(out ? [] : .isSelected)
                }
            }
    }

    private func open() async {
        guard kit == nil else { return }
        // a typed card is drawn with its latest words first
        await library.settle([library.page(id)])
        guard let card = library[id] else { failed = true; return }
        style = card.style
        leaving = card.leaving
        kit = await Studio.off { Studio.kit(card) }
        failed = kit == nil
    }

    private func redraw() async {
        guard let kit else { return }
        if var card = library[id], card.style != style || card.leaving != leaving {
            card.style = style
            card.leaving = leaving
            library.keep(card)
        }
        try? await Task.sleep(for: .milliseconds(60))
        if Task.isCancelled { return }
        let use = kit.without(leaving), style = style
        // a third of the screen's own size is plenty for a preview
        let n = UIScreen.main.nativeBounds.size, w = Int(n.width / 2.5), h = Int(n.height / 2.5)
        let (a, b, c) = await Studio.off {
            (use.lockScreen(style, width: w, height: h).image, use.homeScreen(style, width: w, height: h).image, use.faces.map { ($0, use.widget($0, .small, style).image) })
        }
        if Task.isCancelled { return }
        lock = a
        home = b
        faces = c.map { (face: $0.0, image: $0.1) }
    }

    private func saveWallpapers() async {
        guard let kit else { return }
        saving = true
        defer { saving = false }
        guard await PHPhotoLibrary.requestAuthorization(for: .addOnly) == .authorized else {
            told = "To save them, allow Photos in Settings, Apps, \(Brand.name)."
            return
        }
        let use = kit.without(leaving), style = style, wanted = wanted, n = UIScreen.main.nativeBounds.size, w = Int(n.width), h = Int(n.height)
        let pictures = await Studio.off { Spot.allCases.filter(wanted.contains).compactMap { spot -> Data? in let picture = spot == .lock ? use.lockScreen(style, width: w, height: h) : use.homeScreen(style, width: w, height: h); return picture.image.pngData() } }
        do {
            try await PHPhotoLibrary.shared().performChanges { for d in pictures { PHAssetCreationRequest.forAsset().addResource(with: .photo, data: d, options: nil) } }
            next = true
        } catch { told = "They couldn't be saved. \(error.localizedDescription)" }
    }
}

/// What is left for the person to do on their phone, a step to a line.
struct StepsView: View {
    @Environment(\.dismiss) private var dismiss
    var title: String
    var steps: [String]
    var note = ""

    static func widget(_ kind: String, _ what: String) -> [String] {
        ["Touch and hold an empty spot on your Home Screen.", "Tap Edit, Add Widget, then \(Brand.name), and choose \(kind).", "Touch and hold the new widget, tap Edit Widget, and pick \(what)."]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { i, words in
                        HStack(alignment: .firstTextBaseline, spacing: 14) { Text("\(i + 1)").font(.display(.title2)).foregroundStyle(.tint).frame(width: 22); Text(words) }.accessibilityElement(children: .combine)
                    }
                    if !note.isEmpty { Text(note).font(.app(.subheadline)).foregroundStyle(Theme.quiet) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(24)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", systemImage: "checkmark") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

/// A piece small, made once.
private struct Thumbnail: View {
    let piece: Piece
    @State private var image: UIImage?
    var body: some View {
        ZStack { if let image { Image(uiImage: image).resizable().scaledToFit() } }
            .task { let p = piece; image = await Studio.off { p.image.image.preparingThumbnail(of: p.image.width > p.image.height ? CGSize(width: 300, height: max(1, 300 * p.image.height / p.image.width)) : CGSize(width: max(1, 300 * p.image.width / p.image.height), height: 300)) } }
    }
}

/// A small phone showing a wallpaper, with a clock or icons where they would sit.
private struct Phone: View {
    var picture: UIImage?
    var clock: Bool
    var body: some View {
        let n = UIScreen.main.nativeBounds.size
        Color(.secondarySystemBackground)
            .overlay { if let picture { Image(uiImage: picture).resizable() } else { MoonWait() } }
            .aspectRatio(n.width / n.height, contentMode: .fit)
            .overlay {
                GeometryReader { g in
                    if picture != nil {
                        if clock {
                            VStack(spacing: 0) {
                                Text(Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day())).lineLimit(1).font(.system(size: g.size.width * 0.055, weight: .medium))
                                Text("9:41").font(.system(size: g.size.width * 0.25, weight: .semibold))
                            }
                            .foregroundStyle(ink).frame(maxWidth: .infinity).padding(.top, g.size.height * 0.115)
                        } else {
                            HStack(spacing: g.size.width * 0.085) { ForEach(0..<4, id: \.self) { _ in RoundedRectangle(cornerRadius: g.size.width * 0.04).fill(.white.opacity(0.85)).frame(width: g.size.width * 0.15, height: g.size.width * 0.15) } }
                                .frame(maxWidth: .infinity).position(x: g.size.width / 2, y: g.size.height * 0.93)
                        }
                    }
                }
            }
            .clipShape(.rect(cornerRadius: 24))
            .overlay { RoundedRectangle(cornerRadius: 24).stroke(.black.opacity(0.75), lineWidth: 4) }
    }

    /// Light or dark, whichever reads on what is behind the clock.
    private var ink: Color {
        guard let small = picture?.preparingThumbnail(of: CGSize(width: 9, height: 20)), let p = Pixels(small, long: 20) else { return .black }
        var sum = 0
        for y in p.height * 3 / 20..<p.height * 5 / 20 { for x in 0..<p.width { let i = (y * p.width + x) * 4; sum += Int(p.data[i]) + Int(p.data[i + 1]) + Int(p.data[i + 2]) } }
        return sum / max(1, 3 * p.width * (p.height * 5 / 20 - p.height * 3 / 20)) > 140 ? .black.opacity(0.8) : .white
    }
}
