import CardKit
import PhotosUI
import SwiftUI

/// Everything made so far, and the way to the next thing.
struct ShelfView: View {
    @Environment(Library.self) private var library
    @Namespace private var zoom
    @State private var path: [Client.Page] = []
    @State private var search = ""
    @State private var camera = false
    @State private var choosing = false
    @State private var templates = false
    @State private var chosen: [PhotosPickerItem] = []
    /// Photos whose card has to be pointed out, one after another.
    @State private var unsure: [PhotosPickerItem] = []
    @State private var pile: Pile?
    @State private var lost = 0
    @State private var code = false
    @State private var scan: NewScan?
    @State private var deleting: Client.Page?

    private var cards: [SavedCard] { search.isEmpty ? library.cards : library.cards.filter { $0.title.localizedStandardContains(search) || $0.words?.localizedStandardContains(search) == true } }
    private var handouts: [Handout] {
        search.isEmpty ? library.handouts : library.handouts.filter { h in h.name.localizedStandardContains(search) || h.blocks.contains { ([$0.text] + $0.items).contains { $0.localizedStandardContains(search) } } }
    }
    private var bare: Bool { library.cards.isEmpty && library.handouts.isEmpty }

    var body: some View {
        NavigationStack(path: $path) {
            Group { if bare { empty } else { grid } }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.paper)
                .navigationTitle("Coping Cards")
                .navigationDestination(for: Client.Page.self) { page in
                    Group {
                        switch page {
                        case .card(let id): CardView(id: id)
                        case .handout(let id): HandoutView(id: id)
                        }
                    }
                    .navigationTransition(.zoom(sourceID: page, in: zoom))
                }
                .toolbar {
                    if !bare {
                        ToolbarItem(placement: .primaryAction) {
                            Menu("New", systemImage: "plus") {
                                if Camera.ready { Button("Scan a card", systemImage: "camera") { camera = true } }
                                Button("Cards from photos", systemImage: "photo.on.rectangle") { choosing = true }.disabled(pile != nil)
                                if CodeView.possible { Button("Card from a QR code", systemImage: "qrcode.viewfinder") { code = true } }
                                Button("Handout", systemImage: "doc.text") { templates = true }
                            }
                        }
                    }
                }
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
                if new.ofMany { Task { await showUnsure() } } else { scan = nil; if let id { path = [.card(id)] } }
            }
            .id(new.id)
        }
        .fullScreenCover(isPresented: $code) { CodeView() }
        .overlay(alignment: .bottom) { if let pile { PileView(pile: pile) } }
        .animation(.snappy, value: pile)
        .sheet(isPresented: $templates) { TemplatesView { h in templates = false; library.keep(h); path = [.handout(h.id)] } }
        .onChange(of: library.asked, initial: true) { _, id in
            guard let id else { return }
            library.asked = nil
            if library[id] != nil { path = [.card(id)] }
        }
        #if DEBUG
        .onChange(of: library.filled, initial: true) { if library.filled { showForPictures() } }
        #endif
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
        if lost > 0 { library.problem = lost == 1 ? "One photo couldn't be opened." : "\(lost) photos couldn't be opened." }
    }

    private var empty: some View {
        ScrollView {
            VStack(spacing: 22) {
                if let sample = NewScan.sample?.photo {
                    Button { scan = NewScan.sample } label: {
                        Image(uiImage: sample).resizable().scaledToFit().clipShape(.rect(cornerRadius: Theme.corner, style: .continuous))
                            .shadow(color: .black.opacity(0.15), radius: 16, y: 8)
                    }
                    .buttonStyle(Pressable()).frame(maxWidth: 168).accessibilityLabel("Try a sample card")
                }
                VStack(spacing: 10) {
                    Text("Start with something you made").font(.display(.title))
                    Text("Photograph a card you drew, or start a handout from a template.").foregroundStyle(Theme.quiet)
                }
                .multilineTextAlignment(.center)
                VStack(spacing: 14) {
                    Button { if Camera.ready { camera = true } else { choosing = true } } label: { Text("Scan a card").font(.headline).frame(minWidth: 200).padding(.vertical, 4) }
                        .buttonStyle(.glassProminent).tint(Theme.signature).controlSize(.large)
                    Button("New handout") { templates = true }.buttonStyle(.glass).controlSize(.large)
                    if CodeView.possible { Button("Add a card from its QR code") { code = true }.font(.subheadline).padding(.top, 4) }
                }
            }
            .padding(.horizontal, 32).padding(.vertical, 12)
            .containerRelativeFrame(.horizontal)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var grid: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                if search.isEmpty, !library.favorites.isEmpty { FavoritesRow { path.append($0) }.padding(.horizontal, -20) }
                if !cards.isEmpty { section("Cards") { ForEach(cards) { card in tile(.card(card.id)) { CardTile(card: card) } } } }
                if !handouts.isEmpty { section("Handouts") { ForEach(handouts) { h in tile(.handout(h.id)) { HandoutTile(handout: h) } } } }
            }
            .padding(.horizontal, 20)
            .padding(.top, 10)
            .padding(.bottom, 40)
        }
        .overlay { if cards.isEmpty, handouts.isEmpty { ContentUnavailableView.search(text: search) } }
        .searchable(text: $search, prompt: "Search")
        .animation(.snappy, value: library.cards.map(\.id))
        .animation(.snappy, value: library.handouts.map(\.id))
        .animation(.snappy, value: library.favorites)
    }

    private func section(_ title: String, @ViewBuilder _ tiles: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            GridHeading(text: title)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 18, alignment: .top)], spacing: 26, content: tiles)
        }
    }

    private func tile(_ page: Client.Page, @ViewBuilder _ label: () -> some View) -> some View {
        NavigationLink(value: page) { label().favored(page) }
            .buttonStyle(Pressable())
            .matchedTransitionSource(id: page, in: zoom)
            .contextMenu {
                FavoriteButton(page: page)
                if case .handout(let id) = page, let h = library.handout(id) {
                    Button("Duplicate", systemImage: "plus.square.on.square") {
                        var copy = h.copied()
                        copy.title = h.title.isEmpty ? "" : "\(h.title) copy"
                        library.keep(copy)
                    }
                }
                Button("Delete…", systemImage: "trash", role: .destructive) { deleting = page }
            }
            .confirmationDialog("Delete it? This can't be undone.", isPresented: Binding { deleting == page } set: { if !$0 { deleting = nil } }, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    switch page {
                    case .card(let id): if let card = library[id] { Task { await library.delete(card) } }
                    case .handout(let id): if let h = library.handout(id) { library.delete(h) }
                    }
                }
            } message: { if case .card(let id) = page, library[id]?.key != nil { Text("It goes from its web page too, so printed codes stop working.") } }
    }

    #if DEBUG
    /// The tests' pictures: `-show <screen>` opens there with made-up things.
    private func showForPictures() {
        switch UserDefaults.standard.string(forKey: "show") {
        case "scan": scan = NewScan.sample
        case "templates": templates = true
        case "piece": if let h = library.handouts.first(where: { $0.blocks.contains { $0.kind == .diagram } }) { path = [.handout(h.id)] }
        case "handout", "dress": if let h = library.handouts.first { path = [.handout(h.id)] }
        case "card", "decorate", "print": if let c = library.cards.first { path = [.card(c.id)] }
        default: break
        }
    }
    #endif
}

struct CardTile: View {
    var card: SavedCard
    var body: some View { Tile(title: card.title) { CardPicture(card: card, side: .front, taped: true).padding(18) } }
}

/// The top of a handout, small.
struct HandoutTile: View {
    @Environment(Library.self) private var library
    var handout: Handout
    @State private var image: UIImage?
    private struct Look: Equatable { var handout: Handout; var trims: Int; var pictures: Int }

    var body: some View {
        Tile(title: handout.name) {
            Color.white.overlay(alignment: .top) { if let image { Image(uiImage: image).resizable().scaledToFill() } }
        }
        .task(id: Look(handout: handout, trims: library.trims, pictures: library.pictures)) { image = Press.picture(handout, scale: 1.5) }
    }
}

/// A handout as the small sheet of paper it is.
struct HandoutPicture: View {
    @Environment(Library.self) private var library
    var handout: Handout
    @State private var image: UIImage?
    var body: some View {
        Color.white
            .overlay(alignment: .top) { if let image { Image(uiImage: image).resizable().scaledToFill() } }
            .aspectRatio(0.77, contentMode: .fit)
            .clipShape(.rect(cornerRadius: 3))
            .shadow(color: .black.opacity(0.18), radius: 4, y: 2)
            .accessibilityHidden(true)
            .task(id: "\(handout.id) \(handout.changed) \(library.trims) \(library.pictures)") { image = Press.picture(handout, scale: 1) }
    }
}

struct NewScan: Identifiable {
    let id = UUID()
    let photo: UIImage
    /// One of a pile, with maybe more to come.
    var ofMany = false
    static var sample: NewScan? { Bundle.main.url(forResource: "Sample", withExtension: "jpg").flatMap { UIImage(contentsOfFile: $0.path) }.map { NewScan(photo: $0) } }
}

/// A saved side, read again when the card changes.
struct CardPicture: View {
    var card: SavedCard
    var side: Side
    var taped = false
    private struct Seen: Equatable { var changed: Date; var side: Side }
    @State private var image: UIImage?
    var body: some View {
        ZStack {
            if let image {
                let picture = Image(uiImage: image).resizable().scaledToFit().clipShape(.rect(cornerRadius: 4)).shadow(color: .black.opacity(0.18), radius: 5, y: 2)
                if taped { picture.modifier(Taped(id: card.id)) } else { picture }
            } else { Color.clear }
        }
        .accessibilityLabel(side == .front ? card.title : "\(card.title), back")
        .task(id: Seen(changed: card.changed, side: side)) { let url = Shelf.clean(card.id, side); image = await Studio.off { UIImage(contentsOfFile: url.path)?.preparingForDisplay() } }
    }
}

/// The system's camera.
struct Camera: UIViewControllerRepresentable {
    static var ready: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }
    var done: (UIImage?) -> Void
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let c = UIImagePickerController()
        c.sourceType = .camera
        c.delegate = context.coordinator
        return c
    }
    func updateUIViewController(_ c: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(done: done) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let done: (UIImage?) -> Void
        init(done: @escaping (UIImage?) -> Void) { self.done = done }
        func imagePickerController(_ c: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) { done(info[.originalImage] as? UIImage) }
        func imagePickerControllerDidCancel(_ c: UIImagePickerController) { done(nil) }
    }
}
