import PhotosUI
import SwiftUI

/// Where every new thing starts: scanned, blank, from a template, or from a diagram.
struct CreateView: View {
    @Environment(Library.self) private var library
    @State private var camera = false
    @State private var choosing = false
    @State private var chosen: [PhotosPickerItem] = []
    /// Photos whose card has to be pointed out, one after another.
    @State private var unsure: [PhotosPickerItem] = []
    @State private var pile: Pile?
    @State private var lost = 0
    /// A photo is on its way, maybe from iCloud.
    @State private var opening = false
    @State private var code = false
    @State private var scan: NewScan?
    /// The look everything begun here is made in. The screen itself stays the app's own.
    @AppStorage(PageLook.chosen) private var wears = ""
    /// One of their packs, when its pages are what's shown.
    @State private var pack: UUID?
    private var look: PageLook? { PageLook(rawValue: wears) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    looks
                    LazyVGrid(columns: [GridItem(spacing: 12), GridItem(spacing: 12)], spacing: 12) {
                        way("Scan a card", "camera") { if Camera.ready { camera = true } else { choosing = true } }.disabled(busy)
                        way("Scan from Photos", "photo.on.rectangle") { choosing = true }.disabled(busy)
                        way("Blank card", "rectangle") { library.make(Handout(blocks: [.blank(.words)], material: .cards).wearing(look)) }
                        way("Blank handout", "doc") { library.make(Handout(blocks: [.blank(.words)]).wearing(look)) }
                    }
                    TemplateShelves(look: look, pack: pack) { library.make($0) }
                    part("Start with a diagram") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(alignment: .top, spacing: 14) { ForEach(Diagram.allCases) { d in Button { library.make(Handout(blocks: [.diagram(d)]).wearing(look)) } label: { DiagramTile(diagram: d, look: look) }.buttonStyle(Pressable()) } }
                                .padding(.horizontal, 20).padding(.bottom, 12)
                        }
                        .padding(.horizontal, -20).scrollClipDisabled()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 40)
            }
            .background(Theme.paper.ignoresSafeArea())
            .animation(.smooth, value: wears)
            .animation(.settle, value: pack)
            .sensoryFeedback(.selection, trigger: wears)
            .tabTitle("Create")
            .toolbar {
                if CodeView.possible { ToolbarItem(placement: .primaryAction) { Button("Scan a QR code", systemImage: "qrcode.viewfinder") { code = true } } }
            }
        }
        .fullScreenCover(isPresented: $camera) { Camera { photo in camera = false; if let photo { scan = NewScan(photo: photo) } }.ignoresSafeArea() }
        .photosPicker(isPresented: $choosing, selection: $chosen, maxSelectionCount: 30, matching: .images)
        .onChange(of: chosen) { _, items in
            guard !items.isEmpty else { return }
            chosen = []
            Task {
                if items.count > 1 { await add(items); return }
                opening = true
                defer { opening = false }
                if let photo = await items[0].photo() { scan = NewScan(photo: photo) } else { library.problem = "That photo couldn't be opened." }
            }
        }
        .fullScreenCover(item: $scan) { new in
            ScanView(photo: new.photo) { id in
                if new.ofMany { Task { await showUnsure() } } else { scan = nil; if let id { library.show(.page(.card(id))) } }
            }
            .id(new.each)
        }
        .fullScreenCover(isPresented: $code) { CodeView() }
        .overlay(alignment: .bottom) { if let pile { PileView(words: "Card \(min(pile.done + 1, pile.of)) of \(pile.of)") } else if opening { PileView(words: "Opening the photo") } }
        .animation(.settle, value: pile)
        .animation(.settle, value: opening)
        #if DEBUG
        .onChange(of: library.filled, initial: true) { if library.filled, UserDefaults.standard.string(forKey: "show") == "scan" { scan = NewScan.sample } }
        #endif
    }

    private var busy: Bool { pile != nil || opening }

    private func part(_ title: String, @ViewBuilder _ inside: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 16) { GridHeading(text: title); inside() }.frame(maxWidth: .infinity, alignment: .leading)
    }

    /// What everything here is made in, and then their own packs.
    private var looks: some View {
        LookRow(look: Binding { look } set: { wears = $0?.rawValue ?? ""; pack = nil }, elsewhere: pack.flatMap { library.pack($0) } != nil) {
            ForEach(library.packs.filter { !library.templates($0).isEmpty }) { p in
                LookTile(name: p.name, on: pack == p.id, tap: { pack = p.id }) { Theme.surface.overlay { Fan(sheets: library.sheets(p.pages), scale: 0.95) } }
            }
        }
        .contentMargins(.horizontal, 20, for: .scrollContent)
        .padding(.horizontal, -20)
    }

    private func way(_ title: String, _ icon: String, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) {
            VStack(spacing: 10) {
                Image(systemName: icon).font(.title2).foregroundStyle(.tint).frame(height: 30)
                Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).padding(.vertical, 18).padding(.horizontal, 6)
            .background { RoundedRectangle(cornerRadius: Theme.corner, style: .continuous).fill(Theme.surface).strokeBorder(.primary.opacity(0.08), lineWidth: 0.5) }
            .contentShape(.rect)
        }
        .buttonStyle(Pressable())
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
            if let photo = await unsure.removeFirst().photo() {
                // it can only be asked from here, and they may have gone to look at the library
                if library.place != .create { library.place = .create; try? await Task.sleep(for: .milliseconds(300)) }
                scan = NewScan(photo: photo, ofMany: true)
                return
            }
            lost += 1
        }
        scan = nil
        if library.place == .create { library.place = .library }
        if lost > 0 { library.problem = lost == 1 ? "One photo couldn't be opened." : "\(lost) photos couldn't be opened." }
    }
}

/// Starting points: the app's own in a look, or a pack of someone's.
private struct TemplateShelves: View {
    @Environment(Library.self) private var library
    var look: PageLook?
    var pack: UUID?
    var pick: (Handout) -> Void

    var body: some View {
        let shown = pack.flatMap { library.pack($0) }.map(library.templates) ?? Template.pages(in: look)
        VStack(alignment: .leading, spacing: 28) {
            ByMaterial(handouts: shown) { h in Button { pick(h.copied()) } label: { HandoutTile(handout: h).favored(.handout(h.id)) }.buttonStyle(Pressable()).contextMenu { FavoriteButton(page: .handout(h.id)) } }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private extension Library {
    /// The pages of a pack that can be started from.
    func templates(_ p: Pack) -> [Handout] { p.pages.compactMap { handout($0.id) } }
}

struct NewScan: Identifiable {
    /// A pile is one cover over the app, and each of its photos a screen of its own in it.
    var id: UUID { ofMany ? Self.many : each }
    private static let many = UUID()
    let each = UUID()
    let photo: UIImage
    /// One of a pile, with maybe more to come.
    var ofMany = false
    static var sample: NewScan? { Bundle.main.url(forResource: "Sample", withExtension: "jpg").flatMap { UIImage(contentsOfFile: $0.path) }.map { NewScan(photo: $0) } }
}
