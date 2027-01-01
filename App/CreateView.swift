import PhotosUI
import SwiftUI

/// Where every new thing starts: scanned, from a template, or from nothing.
struct CreateView: View {
    @Environment(Library.self) private var library
    @State private var camera = false
    @State private var choosing = false
    @State private var chosen: [PhotosPickerItem] = []
    /// Photos whose card has to be pointed out, one after another.
    @State private var unsure: [PhotosPickerItem] = []
    @State private var pile: Pile?
    @State private var lost = 0
    @State private var code = false
    @State private var scan: NewScan?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    part("Scan a card") {
                        HStack(spacing: 12) {
                            if Camera.ready { way("Camera", "camera") { camera = true } }
                            way("Photos", "photo.on.rectangle") { choosing = true }.disabled(pile != nil)
                            if CodeView.possible { way("QR code", "qrcode.viewfinder") { code = true } }
                        }
                    }
                    part("Start with nothing") {
                        HStack(spacing: 12) {
                            way("Blank card", "rectangle.portrait") { make(Handout(blocks: [.blank(.words)], material: .cards)) }
                            way("Blank handout", "doc") { make(Handout(blocks: [.blank(.words)])) }
                        }
                    }
                    TemplateShelves { make($0) }
                    part("Start with a diagram") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(alignment: .top, spacing: 14) { ForEach(Diagram.allCases) { d in Button { make(Handout(blocks: [.diagram(d)])) } label: { DiagramTile(diagram: d) }.buttonStyle(Pressable()) } }
                                .padding(.horizontal, 20).padding(.bottom, 12)
                        }
                        .padding(.horizontal, -20).scrollClipDisabled()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 40)
            }
            .background(Theme.paper)
            .navigationTitle("Create")
        }
        .fullScreenCover(isPresented: $camera) { Camera { photo in camera = false; if let photo { scan = NewScan(photo: photo) } }.ignoresSafeArea() }
        .photosPicker(isPresented: $choosing, selection: $chosen, maxSelectionCount: 30, matching: .images)
        .onChange(of: chosen) { _, items in
            guard !items.isEmpty else { return }
            chosen = []
            Task {
                if items.count > 1 { await add(items) } else if let photo = await items[0].photo() { scan = NewScan(photo: photo) } else { library.problem = "That photo couldn't be opened." }
            }
        }
        .fullScreenCover(item: $scan) { new in
            ScanView(photo: new.photo) { id in
                if new.ofMany { Task { await showUnsure() } } else { scan = nil; if let id { library.show(.page(.card(id))) } }
            }
            .id(new.id)
        }
        .fullScreenCover(isPresented: $code) { CodeView() }
        .overlay(alignment: .bottom) { if let pile { PileView(pile: pile) } }
        .animation(.snappy, value: pile)
        #if DEBUG
        .onChange(of: library.filled, initial: true) { if library.filled, UserDefaults.standard.string(forKey: "show") == "scan" { scan = NewScan.sample } }
        #endif
    }

    private func part(_ title: String, @ViewBuilder _ inside: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 16) { GridHeading(text: title); inside() }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func way(_ title: String, _ icon: String, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            VStack(spacing: 10) {
                Image(systemName: icon).font(.title2).foregroundStyle(.tint).frame(height: 30)
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 18).padding(.horizontal, 6)
            .background(Theme.surface, in: .rect(cornerRadius: Theme.corner, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: Theme.corner, style: .continuous).strokeBorder(.primary.opacity(0.08), lineWidth: 0.5) }
            .contentShape(.rect)
        }
        .buttonStyle(Pressable())
    }

    private func make(_ h: Handout) {
        library.keep(h)
        library.show(.edit(h.id))
    }

    /// Many photos at once: each plain card goes straight in, and the rest are shown one by one after.
    private func add(_ items: [PhotosPickerItem]) async {
        var waiting: [PhotosPickerItem] = []
        lost = 0
        pile = Pile(of: items.count)
        for item in items {
            guard let photo = await item.photo() else { lost += 1; pile?.done += 1; continue }
            switch await library.add(photo) {
            case .kept: break
            case .unsure: waiting.append(item)
            case .unread: lost += 1
            case .full: pile = nil; library.problem = "The rest couldn't be saved. Is the iPhone full?"; return
            }
            pile?.done += 1
        }
        pile = nil
        unsure = waiting
        await showUnsure()
    }

    private func showUnsure() async {
        while !unsure.isEmpty {
            if let photo = await unsure.removeFirst().photo() { scan = NewScan(photo: photo, ofMany: true); return }
            lost += 1
        }
        scan = nil
        if library.place == .create { library.place = .library }
        if lost > 0 { library.problem = lost == 1 ? "One photo couldn't be opened." : "\(lost) photos couldn't be opened." }
    }
}

/// Starting points: the app's own, in any look, or a pack of someone's.
struct TemplateShelves: View {
    @Environment(Library.self) private var library
    var pick: (Handout) -> Void
    @State private var look: PageLook?
    /// One of their packs, when that is what's chosen.
    @State private var pack: UUID?

    private func pages(_ p: Pack) -> [Handout] { p.pages.compactMap { library.handout($0.id) } }

    var body: some View {
        let own = pack.flatMap { library.pack($0) }, shown = own.map(pages) ?? Template.pages(in: look)
        VStack(alignment: .leading, spacing: 28) {
            VStack(alignment: .leading, spacing: 12) {
                GridHeading(text: "Templates")
                LookRow(look: Binding { look } set: { look = $0; pack = nil }, elsewhere: own != nil) {
                    ForEach(library.packs.filter { !pages($0).isEmpty }) { p in
                        LookTile(name: p.name, on: pack == p.id, tap: { pack = p.id }) { Theme.surface.overlay { Fan(sheets: library.sheets(p.pages), scale: 0.95) } }
                    }
                }
                .contentMargins(.horizontal, 20, for: .scrollContent)
                .padding(.horizontal, -20)
            }
            ByMaterial(handouts: shown) { h in Button { pick(h.copied()) } label: { HandoutTile(handout: h).favored(.handout(h.id)) }.buttonStyle(Pressable()).contextMenu { FavoriteButton(page: .handout(h.id)) } }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.snappy, value: look)
        .animation(.snappy, value: pack)
        #if DEBUG
        .onAppear { if UserDefaults.standard.string(forKey: "show") == "looks" { look = .poster } }
        #endif
    }
}

struct NewScan: Identifiable {
    let id = UUID()
    let photo: UIImage
    /// One of a pile, with maybe more to come.
    var ofMany = false
    static var sample: NewScan? { Bundle.main.url(forResource: "Sample", withExtension: "jpg").flatMap { UIImage(contentsOfFile: $0.path) }.map { NewScan(photo: $0) } }
}
