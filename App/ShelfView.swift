import CardKit
import SwiftUI

/// Everything made so far, newest first, and the packs and clients it is gathered into.
struct ShelfView: View {
    @Environment(Library.self) private var library
    @Namespace private var zoom
    @State private var path: [Spot] = []
    @State private var search = ""
    @State private var part = Part.first
    @State private var kind = Kind.both
    @State private var byName = false
    @State private var deleting: Spot?
    @State private var naming: Naming?

    enum Part: String, CaseIterable, Identifiable {
        case all = "All", packs = "Packs", clients = "Clients"
        var id: String { rawValue }
        static var first: Part { switch UserDefaults.standard.string(forKey: "show") { case "packs": .packs; case "clients": .clients; default: .all } }
    }
    private enum Kind: String, CaseIterable { case both = "Cards and handouts", cards = "Cards", handouts = "Handouts" }

    /// A card or a handout, as the library lists it.
    private enum Made: Identifiable {
        case card(SavedCard), handout(Handout)
        var id: UUID { switch self { case .card(let c): c.id; case .handout(let h): h.id } }
        var title: String { switch self { case .card(let c): c.title; case .handout(let h): h.name } }
        var made: Date { switch self { case .card(let c): c.made; case .handout(let h): h.made } }
        var note: String { (isCard ? "Card" : "Handout") + " · " + made.formatted(.dateTime.month(.abbreviated).day()) }
        var isCard: Bool { if case .card = self { true } else { false } }
        var words: [String] { switch self { case .card(let c): [c.title, c.words ?? ""]; case .handout(let h): [h.name] + h.blocks.flatMap { [$0.text] + $0.items } } }
    }

    private func match(_ words: String) -> Bool { search.isEmpty || words.localizedStandardContains(search) }
    private var made: [Made] {
        var all: [Made] = []
        // a search looks at everything; and a page that just stopped being a card is only listed once
        let kind = search.isEmpty ? kind : .both
        if kind != .handouts { all += library.cards.filter { library.handout($0.id)?.isCard != false }.map(Made.card) }
        if kind != .cards { all += library.sheets.map(Made.handout) }
        all = all.filter { search.isEmpty || $0.words.contains(where: match) }
        return byName ? all.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending } : all.sorted { $0.made > $1.made }
    }
    private var packs: [Pack] { library.packs.filter { match($0.name) || match($0.by) } }
    private var clients: [Client] { library.clients.filter { match($0.name) } }
    private var bare: Bool { library.cards.isEmpty && library.handouts.isEmpty }

    var body: some View {
        NavigationStack(path: $path) {
            shelf
                .background(Theme.paper)
                .navigationTitle("Library")
                .navigationDestination(for: Spot.self) { place($0) }
                .toolbar { if part != .all || !bare { ToolbarItem(placement: .primaryAction) { tool } } }
                .confirmationDialog(farewell, isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } }, titleVisibility: .visible, presenting: deleting) { spot in
                    Button("Delete", role: .destructive) { delete(spot) }
                }
        }
        .naming($naming) { kind, name in
            switch kind {
            case .pack: let p = Pack(name: name); library.keep(p); path = [.set(p.id)]
            case .client: let c = Client(name: name); library.keep(c); path = [.set(c.id)]
            }
        }
        .onChange(of: library.asked, initial: true) { _, spot in
            guard let spot else { return }
            library.asked = nil
            // leaving the editor lands on what was made
            if case .edit(let id) = spot { path = [.page(.handout(id)), spot] } else { path = [spot] }
        }
        #if DEBUG
        .onChange(of: library.filled, initial: true) { if library.filled { showForPictures() } }
        #endif
    }

    @ViewBuilder private func place(_ spot: Spot) -> some View {
        switch spot {
        case .page(let p): ItemView(id: p.id) { path[path.count - 1] = $0 }.navigationTransition(.zoom(sourceID: spot, in: zoom))
        case .set(let id): SetView(id: id).navigationTransition(.zoom(sourceID: spot, in: zoom))
        case .edit(let id): HandoutView(id: id)
        }
    }

    @ViewBuilder private var tool: some View {
        switch part {
        case .all:
            if !bare {
                Menu("Show and sort", systemImage: kind == .both ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill") {
                    Picker("Show", selection: $kind) { ForEach(Kind.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                    Picker("Sort", selection: $byName) { Text("Newest first").tag(false); Text("By name").tag(true) }
                }
                .pickerStyle(.inline)
            }
        case .packs: Button("New pack", systemImage: "plus") { naming = .pack }
        case .clients: Button("New client", systemImage: "plus") { naming = .client }
        }
    }

    private var shelf: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if search.isEmpty {
                    Picker("Show", selection: $part) { ForEach(Part.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                    nothing
                    switch part {
                    case .all: if !bare { everything }
                    case .packs: packGrid
                    case .clients: grid { ForEach(clients) { clientTile($0) } }
                    }
                } else { found }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 40)
        }
        .overlay { if !search.isEmpty, made.isEmpty, packs.isEmpty, clients.isEmpty { ContentUnavailableView.search(text: search) } }
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search")
        .animation(.snappy, value: library.cards.map(\.id))
        .animation(.snappy, value: library.handouts.map(\.id))
        .animation(.snappy, value: library.packs)
        .animation(.snappy, value: library.clients)
        .animation(.snappy, value: library.favorites)
    }

    @ViewBuilder private var nothing: some View {
        switch part {
        case .all where bare:
            lone("Start with something you made", "Photograph a card you drew, or type one. Everything you make is kept here.", "Make the first one") { library.place = .create }
        case .packs where library.packs.isEmpty:
            lone("No packs yet", "Keep what goes together in a pack, to send at once or turn through in a widget.", "New pack") { naming = .pack }
        case .clients where library.clients.isEmpty:
            lone("No clients yet", "Put together a set for each one. Use a nickname; it stays on this iPhone and is never on what you send.", "New client") { naming = .client }
        default: EmptyView()
        }
    }

    private func lone(_ title: String, _ words: String, _ button: String, _ tap: @escaping () -> Void) -> some View {
        Nothing(title: title, words: words, button: button, tap: tap).containerRelativeFrame(.vertical) { h, _ in h * 0.7 }
    }

    /// The favorites first, then everything else; nothing is shown twice.
    @ViewBuilder private var everything: some View {
        let all = made, close = all.filter { library.favorites.contains(library.page($0.id)) }, rest = all.filter { !library.favorites.contains(library.page($0.id)) }
        if !close.isEmpty {
            VStack(alignment: .leading, spacing: 16) { GridHeading(text: "Favorites"); grid { ForEach(close) { tile($0) } } }
        }
        if !rest.isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                if !close.isEmpty { GridHeading(text: "Everything else") }
                grid { ForEach(rest) { tile($0) } }
            }
        }
        if all.isEmpty { Text("No \(kind.rawValue.lowercased()) yet.").foregroundStyle(Theme.quiet) }
    }

    private var packGrid: some View { grid { ForEach(packs) { packTile($0) } } }

    @ViewBuilder private var found: some View {
        let all = made
        if !all.isEmpty { grid { ForEach(all) { tile($0) } } }
        if !packs.isEmpty { VStack(alignment: .leading, spacing: 16) { GridHeading(text: "Packs"); packGrid } }
        if !clients.isEmpty { VStack(alignment: .leading, spacing: 16) { GridHeading(text: "Clients"); grid { ForEach(clients) { clientTile($0) } } } }
    }

    private func grid(@ViewBuilder _ tiles: () -> some View) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 18, alignment: .top)], spacing: 26) { tiles() }
    }

    private func link(_ spot: Spot, @ViewBuilder _ label: () -> some View) -> some View {
        NavigationLink(value: spot) { label() }.buttonStyle(Pressable()).matchedTransitionSource(id: spot, in: zoom)
    }

    private func tile(_ one: Made) -> some View {
        let page = library.page(one.id)
        return link(.page(page)) {
            Group { switch one { case .card(let c): CardTile(card: c, note: one.note); case .handout(let h): HandoutTile(handout: h, note: one.note) } }.favored(page)
        }
        .contextMenu {
            FavoriteButton(page: page)
            if let h = library.handout(one.id) { Button("Duplicate", systemImage: "plus.square.on.square") { library.duplicate(h) } }
            Button("Delete…", systemImage: "trash", role: .destructive) { deleting = .page(page) }
        }
    }

    private func packTile(_ p: Pack) -> some View { setTile(p.id, p.name, p.pages, p.by) }
    private func clientTile(_ c: Client) -> some View { setTile(c.id, c.name, c.pages) }

    private func setTile(_ id: UUID, _ name: String, _ pages: [Client.Page], _ by: String = "") -> some View {
        link(.set(id)) {
            Tile(title: name, note: !by.isEmpty ? by : pages.isEmpty ? "Empty" : pages.count == 1 ? "1 item" : "\(pages.count) items") { Fan(sheets: library.sheets(pages), scale: 1.9) }
        }
        .contextMenu { Button("Delete…", systemImage: "trash", role: .destructive) { deleting = .set(id) } }
    }

    private var farewell: String {
        switch deleting {
        case .page(let p): library[p.id]?.key != nil ? "Delete this card, here and online? Printed codes will stop working." : "Delete “\(library[p.id]?.title ?? library.handout(p.id)?.name ?? "")”? This can't be undone."
        case .set(let id): library.client(id).map { Naming.client.farewell($0.name) } ?? Naming.pack.farewell(library.pack(id)?.name ?? "")
        default: ""
        }
    }

    private func delete(_ spot: Spot) {
        switch spot {
        case .page(let p): Task { await library.delete(p.id) }
        case .set(let id): if let p = library.pack(id) { library.delete(p) } else if let c = library.client(id) { library.delete(c) }
        case .edit: break
        }
    }

    #if DEBUG
    /// The tests' pictures: `-show <screen>` opens there with made-up things.
    private func showForPictures() {
        switch UserDefaults.standard.string(forKey: "show") {
        case "piece": if let h = library.sheets.first(where: { $0.blocks.contains { $0.kind == .diagram } }) { library.show(.edit(h.id)) }
        case "handout", "dress": if let h = library.sheets.first { library.show(.edit(h.id)) }
        case "read", "usepage": if let h = library.sheets.first { path = [.page(.handout(h.id))] }
        case "card", "use", "widget", "wallpaper", "print", "code", "send", "add": if let c = library.scanned.first { path = [.page(.card(c.id))] }
        case "typed", "typedwidget": if let c = library.cards.first(where: { $0.typed == true }) { path = [.page(.handout(c.id))] }
        case "pack": if let p = library.packs.first { path = [.set(p.id)] }
        case "emptypack": if let p = library.packs.last { path = [.set(p.id)] }
        case "client": if let c = library.clients.first { path = [.set(c.id)] }
        default: break
        }
    }
    #endif
}

/// Somewhere in the library: a card or handout, its editor, or a pack or client's set.
enum Spot: Hashable { case page(Client.Page), edit(UUID), set(UUID) }

struct CardTile: View {
    var card: SavedCard
    var note = ""
    var body: some View { Tile(title: card.title, note: note) { CardPicture(card: card, side: .front, taped: true).padding(18) } }
}

/// The top of a handout, small.
struct HandoutTile: View {
    @Environment(Library.self) private var library
    var handout: Handout
    var note = ""
    @State private var image: UIImage?
    private struct Look: Equatable { var handout: Handout; var trims: Int; var pictures: Int }

    var body: some View {
        Tile(title: handout.name, note: note) {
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
