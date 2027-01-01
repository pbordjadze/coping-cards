import CardKit
import SwiftUI

/// Everything made so far: cards, handouts, packs and clients, in one place.
struct ShelfView: View {
    @Environment(Library.self) private var library
    @Namespace private var zoom
    @State private var path: [Spot] = []
    @State private var search = ""
    @State private var only = Only.first
    @State private var deleting: Client.Page?
    @State private var naming: Naming?

    /// What is being looked at, when it isn't all of it.
    enum Only: String, CaseIterable, Identifiable {
        case all = "All", cards = "Cards", handouts = "Handouts", packs = "Packs", clients = "Clients"
        var id: String { rawValue }
        static var first: Only { switch UserDefaults.standard.string(forKey: "show") { case "packs": .packs; case "clients": .clients; default: .all } }
    }
    /// How many of a kind show among all the rest.
    private let few = 4

    private func match(_ words: String?) -> Bool { search.isEmpty || words?.localizedStandardContains(search) == true }
    private var cards: [SavedCard] { library.cards.filter { match($0.title) || match($0.words) } }
    private var handouts: [Handout] { library.sheets.filter { h in match(h.name) || h.blocks.contains { ([$0.text] + $0.items).contains(where: match) } } }
    private var packs: [Pack] { library.packs.filter { match($0.name) || match($0.by) } }
    private var clients: [Client] { library.clients.filter { match($0.name) } }
    private var bare: Bool { library.cards.isEmpty && library.handouts.isEmpty && library.packs.isEmpty && library.clients.isEmpty }

    var body: some View {
        NavigationStack(path: $path) {
            Group { if bare { empty } else { shelves } }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.paper)
                .navigationTitle("Library")
                .navigationDestination(for: Spot.self) { spot in
                    Group {
                        switch spot {
                        case .page(let p): PageView(id: p.id)
                        case .edit(let id): HandoutView(id: id)
                        case .pack(let id): PackView(id: id) { path.append(.page($0)) }
                        case .client(let id): ClientView(id: id)
                        }
                    }
                    .navigationTransition(.zoom(sourceID: spot, in: zoom))
                }
                .toolbar {
                    if !bare {
                        ToolbarItem(placement: .primaryAction) {
                            Menu("New", systemImage: "plus") {
                                Button("Card or handout", systemImage: "square.and.pencil") { library.place = .create }
                                Button("Pack", systemImage: "shippingbox") { naming = .pack }
                                Button("Client", systemImage: "person") { naming = .client }
                            }
                        }
                    }
                }
        }
        .naming($naming) { kind, name in
            switch kind {
            case .pack: let p = Pack(name: name); library.keep(p); path = [.pack(p.id)]
            case .client: let c = Client(name: name); library.keep(c); path = [.client(c.id)]
            }
        }
        .onChange(of: library.asked, initial: true) { _, spot in
            guard let spot else { return }
            library.asked = nil
            path = [spot]
        }
        #if DEBUG
        .onChange(of: library.filled, initial: true) { if library.filled { showForPictures() } }
        #endif
    }

    private var empty: some View {
        ScrollView {
            VStack(spacing: 22) {
                if let sample = NewScan.sample?.photo {
                    Image(uiImage: sample).resizable().scaledToFit().clipShape(.rect(cornerRadius: Theme.corner, style: .continuous))
                        .shadow(color: .black.opacity(0.15), radius: 16, y: 8).frame(maxWidth: 168).accessibilityHidden(true)
                }
                VStack(spacing: 10) {
                    Text("Start with something you made").font(.display(.title))
                    Text("Photograph a card you drew, or type one from a template. Everything you make is kept here.").foregroundStyle(Theme.quiet)
                }
                .multilineTextAlignment(.center)
                Button { library.place = .create } label: { Text("Make the first one").font(.headline).frame(minWidth: 200).padding(.vertical, 4) }
                    .buttonStyle(.glassProminent).tint(Theme.signature).controlSize(.large)
            }
            .padding(.horizontal, 32).padding(.vertical, 12)
            .containerRelativeFrame(.horizontal)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var shelves: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                chips
                if only == .all, search.isEmpty, !library.favorites.isEmpty { FavoritesRow { path.append(.page($0)) }.padding(.horizontal, -20) }
                cardShelf
                handoutShelf
                packShelf
                clientShelf
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 40)
        }
        .overlay { if !search.isEmpty, cards.isEmpty, handouts.isEmpty, packs.isEmpty, clients.isEmpty { ContentUnavailableView.search(text: search) } }
        .searchable(text: $search, prompt: "Search")
        .animation(.snappy, value: library.cards.map(\.id))
        .animation(.snappy, value: library.handouts.map(\.id))
        .animation(.snappy, value: library.favorites)
        .animation(.snappy, value: only)
    }

    private var cardShelf: some View {
        section(.cards, cards.map(\.id), none: "Scan a card, or start one from a template.") { id in
            if let card = library[id] { tile(library.page(id)) { CardTile(card: card) } }
        }
    }

    private var handoutShelf: some View {
        section(.handouts, handouts.map(\.id), none: "Worksheets, check-ins and pages to read go here.") { id in
            if let h = library.handout(id) { tile(.handout(id)) { HandoutTile(handout: h) } }
        }
    }

    private var packShelf: some View {
        section(.packs, packs.map(\.id), none: "Gather cards and handouts that go together.") { id in
            if let p = library.pack(id) { packTile(.pack(id), p.name, p.by.isEmpty ? (p.pages.count == 1 ? "1 thing" : "\(p.pages.count) things") : p.by, library.sheets(p.pages)).modifier(Deletable(what: "pack") { library.delete(p) }) }
        }
    }

    private var clientShelf: some View {
        section(.clients, clients.map(\.id), none: "A set of cards and handouts for each client, kept on this iPhone.") { id in
            if let c = library.client(id) { packTile(.client(id), c.name, c.pages.count == 1 ? "1 thing" : "\(c.pages.count) things", library.sheets(c.pages)).modifier(Deletable(what: "client") { library.delete(c) }) }
        }
    }

    private func packTile(_ spot: Spot, _ name: String, _ note: String, _ sheets: [Fan.Sheet]) -> some View {
        link(spot) { Tile(title: name, note: note) {
            if sheets.isEmpty { Image(systemName: "plus").font(.title).foregroundStyle(Theme.quiet) } else { Fan(sheets: sheets, scale: 1.9) }
        } }
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Only.allCases) { o in
                    Button { only = o } label: {
                        Text(o.rawValue).font(.subheadline.weight(.semibold)).foregroundStyle(only == o ? Color.white : Color.primary)
                            .padding(.horizontal, 11).padding(.vertical, 9)
                            .background(only == o ? Theme.signature : Theme.surface, in: .capsule)
                            .overlay { Capsule().strokeBorder(.primary.opacity(0.08), lineWidth: 0.5) }
                    }
                    .buttonStyle(Pressable())
                    .accessibilityAddTraits(only == o ? .isSelected : [])
                }
            }
            .padding(.horizontal, 20)
        }
        .padding(.horizontal, -20)
    }

    /// One kind of thing: the first few among all, or every one when it is all that is looked at.
    @ViewBuilder private func section(_ kind: Only, _ ids: [UUID], none: String, @ViewBuilder _ one: @escaping (UUID) -> some View) -> some View {
        let whole = only == kind || !search.isEmpty
        if only == .all || only == kind, !ids.isEmpty || only == kind && search.isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    GridHeading(text: kind.rawValue)
                    Spacer()
                    if !whole, ids.count > few { Button("See all \(ids.count)") { only = kind }.font(.subheadline.weight(.semibold)) }
                }
                if ids.isEmpty { Text(none).foregroundStyle(Theme.quiet) }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 18, alignment: .top)], spacing: 26) {
                    ForEach(whole ? ids : Array(ids.prefix(few)), id: \.self) { one($0) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func link(_ spot: Spot, @ViewBuilder _ label: () -> some View) -> some View {
        NavigationLink(value: spot) { label() }.buttonStyle(Pressable()).matchedTransitionSource(id: spot, in: zoom)
    }

    private func tile(_ page: Client.Page, @ViewBuilder _ label: () -> some View) -> some View {
        link(.page(page)) { label().favored(page) }
            .contextMenu {
                FavoriteButton(page: page)
                if let h = library.handout(page.id) {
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
                    if let card = library[page.id] { Task { await library.delete(card) } } else if let h = library.handout(page.id) { library.delete(h) }
                }
            } message: { if library[page.id]?.key != nil { Text("It goes from its web page too, so printed codes stop working.") } }
    }

    #if DEBUG
    /// The tests' pictures: `-show <screen>` opens there with made-up things.
    private func showForPictures() {
        switch UserDefaults.standard.string(forKey: "show") {
        case "piece": if let h = library.sheets.first(where: { $0.blocks.contains { $0.kind == .diagram } }) { path = [.edit(h.id)] }
        case "looked", "lookcard":
            let show = UserDefaults.standard.string(forKey: "show"), h = show == "looked" ? Template.pages(in: .glow)[4].copied() : Template.pages(in: .cut)[0].copied()
            library.keep(h)
            Task { await library.settle([.handout(h.id)]); path = [show == "looked" ? .edit(h.id) : .page(.handout(h.id))] }
        case "handout", "dress", "usepage": if let h = library.sheets.first { path = [.edit(h.id)] }
        case "card", "use", "widget", "wallpaper", "print", "add": if let c = library.scanned.first { path = [.page(.card(c.id))] }
        case "typed", "typedwidget": if let c = library.cards.first(where: { $0.typed == true }) { path = [.page(.handout(c.id))] }
        case "pack": if let p = library.packs.first { path = [.pack(p.id)] }
        case "emptypack": if let p = library.packs.last { path = [.pack(p.id)] }
        case "client": if let c = library.clients.first { path = [.client(c.id)] }
        default: break
        }
    }
    #endif
}

/// Touch and hold to delete a pack or a client's set. What is in it stays in the library.
struct Deletable: ViewModifier {
    var what: String
    var delete: () -> Void
    @State private var asking = false
    func body(content: Content) -> some View {
        content
            .contextMenu { Button("Delete \(what)…", systemImage: "trash", role: .destructive) { asking = true } }
            .confirmationDialog("Delete this \(what)? The cards and handouts stay in your library.", isPresented: $asking, titleVisibility: .visible) { Button("Delete", role: .destructive, action: delete) }
    }
}

/// A card, or else a page to type on. Which one is settled as it opens: a page made into a card is still being typed.
private struct PageView: View {
    @Environment(Library.self) private var library
    let id: UUID
    @State private var card: Bool?
    var body: some View {
        let isCard = card ?? (library[id] != nil)
        Group { if isCard, library[id] != nil || library.handout(id) == nil { CardView(id: id) } else { HandoutView(id: id) } }.onAppear { if card == nil { card = isCard } }
    }
}

/// Somewhere in the library.
enum Spot: Hashable { case page(Client.Page), edit(UUID), pack(UUID), client(UUID) }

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
            (handout.style?.ground.color ?? .white).overlay(alignment: .top) { if let image { Image(uiImage: image).resizable().scaledToFill() } }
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
        (handout.style?.ground.color ?? .white)
            .overlay(alignment: .top) { if let image { Image(uiImage: image).resizable().scaledToFill() } }
            .aspectRatio(0.77, contentMode: .fit)
            .clipShape(.rect(cornerRadius: 3))
            .shadow(color: .black.opacity(0.18), radius: 4, y: 2)
            .accessibilityHidden(true)
            .task(id: "\(handout.id) \(handout.changed) \(library.trims) \(library.pictures)") { image = Press.picture(handout, scale: 1) }
    }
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
