import CardKit
import Photos
import SwiftUI

/// Wallpapers, or widgets, made from one card.
struct DecorateView: View {
    @Environment(Library.self) private var library
    let id: UUID
    /// The widgets, or else the wallpapers.
    var widgets: Bool
    @State private var kit: Kit?
    @State private var failed = false
    @State private var style = Style()
    @State private var leaving: Set<Int> = []
    @State private var lock: UIImage?
    @State private var home: UIImage?
    @State private var faces: [(face: WidgetFace, image: UIImage)] = []
    @State private var told: String?
    @State private var saving = false

    private struct Choice: Equatable { var style: Style; var leaving: Set<Int>; var ready: Bool }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if failed { ContentUnavailableView("This card's photo couldn't be opened", systemImage: "photo.badge.exclamationmark") } else {
                    if widgets { widgetFaces } else { phones }
                    if let kit { choices(kit); if widgets { widgetSteps } else { save }; if kit.hasPieces || !leaving.isEmpty { pieces(kit) } }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
        }
        .background(Theme.paper)
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle(widgets ? "Widget" : "Wallpaper")
        .navigationBarTitleDisplayMode(.inline)
        .task { await open() }
        .task(id: Choice(style: style, leaving: leaving, ready: kit != nil)) { await redraw() }
    }

    private var phones: some View {
        HStack(spacing: 16) {
            Phone(picture: lock, clock: true).accessibilityLabel("Lock Screen")
            Phone(picture: home, clock: false).accessibilityLabel("Home Screen")
        }
    }

    private func choices(_ kit: Kit) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if kit.hasPieces {
                Picker("Layout", selection: $style.layout) { Text("Whole card").tag(Style.Layout.whole); Text("Laid out").tag(Style.Layout.pieces); Text("Scattered").tag(Style.Layout.scattered) }.pickerStyle(.segmented)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(Array(kit.backs.enumerated()), id: \.offset) { i, tint in
                            Button { style.back = tint } label: {
                                Circle().fill(tint.color).overlay { Circle().stroke(.secondary.opacity(0.4)) }.frame(width: 36, height: 36)
                                    .padding(4).overlay { if style.back == tint { Circle().stroke(.tint, lineWidth: 3) } }
                            }
                            .accessibilityLabel("Background \(i + 1)")
                            .accessibilityAddTraits(style.back == tint ? .isSelected : [])
                        }
                    }
                    .padding(2)
                }
            }
        }
    }

    private var save: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { Task { await saveWallpapers() } } label: { Label("Save both wallpapers", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity) }
                .buttonStyle(.glassProminent).tint(Theme.signature).controlSize(.large).disabled(saving || lock == nil)
            if let told { Text(told).font(.callout) }
            Text("Then, in Photos, open one and tap Share, Use as Wallpaper. iPhone asks you to do this part yourself.").font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var widgetFaces: some View {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(faces, id: \.face) { w in
                        Image(uiImage: w.image).resizable().scaledToFit().frame(height: 130).clipShape(.rect(cornerRadius: 20)).shadow(color: .black.opacity(0.12), radius: 4, y: 2)
                            .accessibilityLabel(["card": "The whole card", "words": "Its words", "sticker": "Its pictures", "pattern": "Its pattern"][w.face.rawValue] ?? "")
                    }
                }
                .padding(.vertical, 4)
            }
    }

    private var widgetSteps: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 12) {
                step(1, "Touch and hold an empty spot on your Home Screen, then tap Edit, Add Widget, Coping Cards.")
                step(2, "Choose **Card** for this card, or **Pack** to turn through several with a tap. Every card in your library can be a widget, scanned or typed.")
                step(3, "Touch and hold the widget, tap Edit Widget, and pick “\(library[id]?.title ?? "")”.")
            }
            Text("For the Lock Screen, touch and hold it, then tap Customize and Add Widgets.").font(.footnote).foregroundStyle(Theme.quiet)
        }
    }

    private func step(_ n: Int, _ words: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) { Text("\(n)").font(.display(.headline)).foregroundStyle(.tint).frame(width: 18); Text(words) }.accessibilityElement(children: .combine)
    }

    private func pieces(_ kit: Kit) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Pieces").font(.display(.title2))
            Text("Tap one to leave it out.").font(.footnote).foregroundStyle(.secondary)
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
    }

    private func open() async {
        guard kit == nil, let card = library[id] else { return }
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
            told = "To save them, allow Photos in Settings, Apps, Coping Cards."
            return
        }
        let use = kit.without(leaving), style = style, n = UIScreen.main.nativeBounds.size
        let pictures = await Studio.off { [use.lockScreen(style, width: Int(n.width), height: Int(n.height)), use.homeScreen(style, width: Int(n.width), height: Int(n.height))].compactMap { $0.image.pngData() } }
        do {
            try await PHPhotoLibrary.shared().performChanges { for d in pictures { PHAssetCreationRequest.forAsset().addResource(with: .photo, data: d, options: nil) } }
            told = "Saved. They're the newest two pictures in Photos."
        } catch { told = "They couldn't be saved. \(error.localizedDescription)" }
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
            .overlay { if let picture { Image(uiImage: picture).resizable() } else { ProgressView() } }
            .aspectRatio(n.width / n.height, contentMode: .fit)
            .overlay {
                GeometryReader { g in
                    if picture != nil {
                        if clock {
                            VStack(spacing: 0) {
                                Text("Wednesday, December 30").font(.system(size: g.size.width * 0.055, weight: .medium))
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
