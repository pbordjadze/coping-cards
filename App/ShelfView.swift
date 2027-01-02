import CardKit
import SwiftUI

/// Everything made so far, newest first, and the packs and clients it is gathered into.
struct ShelfView: View {
    @Environment(Library.self) private var library
    @Namespace private var zoom
    /// Spots, and tools from inside a pack.
    @State private var path = NavigationPath()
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
        var day: String { made.formatted(.dateTime.month(.abbreviated).day()) }
        var note: String { (isCard ? "Card" : "Handout") + " · " + day }
        var isCard: Bool { if case .card = self { true } else { false } }
        var words: [String] { switch self { case .card(let c): [c.title, c.words ?? ""]; case .handout(let h): [h.name] + h.blocks.flatMap(\.said) } }
    }

    private func go(_ spots: [Spot]) { path = NavigationPath(spots) }

    private var wanted: String { search.trimmingCharacters(in: .whitespaces) }
    private func match(_ words: String) -> Bool { wanted.isEmpty || words.localizedStandardContains(wanted) }
    private var made: [Made] {
        var all: [Made] = []
        // a search looks at everything; and a page that just stopped being a card is only listed once
        let kind = wanted.isEmpty ? kind : .both
        if kind != .handouts { all += library.cards.filter { library.handout($0.id)?.isCard != false }.map(Made.card) }
        if kind != .cards { all += library.sheets.map(Made.handout) }
        all = all.filter { wanted.isEmpty || $0.words.contains(where: match) }
        return byName ? all.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending } : all.sorted { $0.made > $1.made }
    }
    private var packs: [Pack] { library.packs.filter { match($0.name) || match($0.by) } }
    private var starters: [Starter] { library.starters.filter { match($0.name) || match($0.note) } }
    private var clients: [Client] { library.clients.filter { match($0.name) } }
    private var bare: Bool { library.cards.isEmpty && library.handouts.isEmpty }

    var body: some View {
        NavigationStack(path: $path) {
            shelf
                .background(Theme.paper)
                .tabTitle("Library")
                .navigationDestination(for: Spot.self) { place($0) }
                .opensTools(zoom)
                .toolbar { if part != .all || !bare { ToolbarItem(placement: .primaryAction) { tool } } }
        }
        .naming($naming) { kind, name in
            switch kind {
            case .pack: let p = Pack(name: name); library.keep(p); go([.set(p.id)])
            case .client: let c = Client(name: name); library.keep(c); go([.set(c.id)])
            }
        }
        .onChange(of: library.asked, initial: true) { _, spot in
            guard let spot else { return }
            library.asked = nil
            // leaving the editor lands on what was made
            if case .edit(let id) = spot { go([.page(.handout(id)), spot]) } else { go([spot]) }
        }
        #if DEBUG
        .onChange(of: library.filled, initial: true) { if library.filled { showForPictures() } }
        #endif
    }

    @ViewBuilder private func place(_ spot: Spot) -> some View {
        switch spot {
        case .page(let p): ItemView(id: p.id) { path.removeLast(); path.append($0) }.navigationTransition(.zoom(sourceID: spot, in: zoom))
        case .set(let id): SetView(id: id).navigationTransition(.zoom(sourceID: spot, in: zoom))
        case .edit(let id): HandoutView(id: id)
        case .starter(let id): StarterView(id: id, zoom: zoom).navigationTransition(.zoom(sourceID: spot, in: zoom))
        case .sample(let id): SampleView(id: id) { path.removeLast(); path.append($0) }.navigationTransition(.zoom(sourceID: spot, in: zoom))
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
                if wanted.isEmpty {
                    Picker("Show", selection: $part) { ForEach(Part.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                    nothing
                    switch part {
                    case .all: if !bare { everything }
                    case .packs: packShelves
                    case .clients: grid { ForEach(clients) { clientTile($0) } }
                    }
                } else { found }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 40)
        }
        .overlay { if !wanted.isEmpty, made.isEmpty, packs.isEmpty, starters.isEmpty, clients.isEmpty { EmptyPlace("No results for “\(wanted)”", "magnifyingglass", "Check the spelling or try a new search.") } }
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search")
        .animation(.settle, value: library.cards.map(\.id))
        .animation(.settle, value: library.handouts.map(\.id))
        .animation(.settle, value: library.packs)
        .animation(.settle, value: library.clients)
        .animation(.settle, value: library.favorites)
    }

    @ViewBuilder private var nothing: some View {
        switch part {
        case .all where bare:
            lone("Start with something you made", "Photograph a card you drew, or type one. Everything you make is kept here.", "Make the first one") { library.place = .create }
        case .packs where library.packs.isEmpty && library.starters.isEmpty && !library.someHidden:
            lone("No packs yet", "Keep what goes together in a pack, to send at once or turn through in a widget.", "New pack") { naming = .pack }
        case .clients where library.clients.isEmpty:
            lone("No clients yet", "Put together a set for each one. Use a nickname; it stays on this iPhone and is never on what you send.", "New client") { naming = .client }
        default: EmptyView()
        }
    }

    private func lone(_ title: String, _ words: String, _ button: String, _ tap: @escaping () -> Void) -> some View {
        Nothing(title: title, words: words, button: button, tap: tap).fixedSize(horizontal: false, vertical: true).padding(.top, 50)
    }

    /// The favorites first, then everything else; nothing is shown twice.
    @ViewBuilder private var everything: some View {
        let samples = kind == .both ? library.favorites.compactMap { Template.find($0.id) } : []
        let all = made, close = all.filter { library.favorites.contains(library.page($0.id)) }, rest = all.filter { !library.favorites.contains(library.page($0.id)) }
        if !close.isEmpty || !samples.isEmpty {
            VStack(alignment: .leading, spacing: 16) { HStack(spacing: 8) { GridHeading(text: "Favorites"); Gem().frame(width: 18, height: 18).accessibilityHidden(true) }; grid { ForEach(Array(close.enumerated()), id: \.element.id) { i, one in tile(one).comesOut(i) }; ForEach(samples) { sampleTile($0) } } }
        }
        if !rest.isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                if !close.isEmpty || !samples.isEmpty { GridHeading(text: "Everything else") }
                grid { ForEach(Array(rest.enumerated()), id: \.element.id) { i, one in tile(one).comesOut(i + close.count) } }
            }
        }
        if all.isEmpty { Text("No \(kind.rawValue.lowercased()) yet.").foregroundStyle(Theme.quiet) }
    }

    private var packGrid: some View { grid { ForEach(packs) { packTile($0) }; ForEach(starters) { starterTile($0) } } }

    /// Someone's own packs, then the ones that come with the app.
    @ViewBuilder private var packShelves: some View {
        VStack(alignment: .leading, spacing: 16) {
            GridHeading(text: "Yours")
            if packs.isEmpty { Text("Keep what goes together in a pack, to send at once or turn through in a widget.").foregroundStyle(Theme.quiet) } else { grid { ForEach(packs) { packTile($0) } } }
        }
        VStack(alignment: .leading, spacing: 16) {
            if !starters.isEmpty { GridHeading(text: "Ready-made"); grid { ForEach(starters) { starterTile($0) } } }
            if library.someHidden { Button("Bring back deleted ready-made packs") { withAnimation(.settle) { library.restoreStarters() } }.font(.app(.subheadline, .semibold)) }
        }
    }

    private func starterTile(_ s: Starter) -> some View {
        asking(.starter(s.id)) { link(.starter(s.id)) { Tile(title: s.name, note: s.note) { Fan(sheets: s.pages.prefix(3).map(Fan.Sheet.handout), scale: 1.9) } }
            .contextMenu { Button("Delete…", systemImage: "trash", role: .destructive) { deleting = .starter(s.id) } } }
    }

    @ViewBuilder private var found: some View {
        let all = made
        if !all.isEmpty { grid { ForEach(all) { tile($0) } } }
        if !packs.isEmpty || !starters.isEmpty { VStack(alignment: .leading, spacing: 16) { GridHeading(text: "Packs"); packGrid } }
        if !clients.isEmpty { VStack(alignment: .leading, spacing: 16) { GridHeading(text: "Clients"); grid { ForEach(clients) { clientTile($0) } } } }
    }

    private func grid(@ViewBuilder _ tiles: () -> some View) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 18, alignment: .top)], spacing: 26) { tiles() }
    }

    private func link(_ spot: Spot, @ViewBuilder _ label: () -> some View) -> some View {
        NavigationLink(value: spot) { label() }.buttonStyle(Pressable()).matchedTransitionSource(id: spot, in: zoom)
    }

    /// The question before something is deleted hangs from its own tile: on the whole screen it pointed at the middle.
    private func asking(_ spot: Spot, @ViewBuilder _ tile: () -> some View) -> some View {
        tile().confirmationDialog(farewell(spot), isPresented: Binding { deleting == spot } set: { if !$0, deleting == spot { deleting = nil } }, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { delete(spot) }
        }
    }

    private func tile(_ one: Made) -> some View {
        let page = library.page(one.id), note = library.handout(one.id)?.filling == true ? "Filled in · \(one.day)" : one.note
        return asking(.page(page)) { link(.page(page)) {
            Group { switch one { case .card(let c): CardTile(card: c, note: note); case .handout(let h): HandoutTile(handout: h, note: note) } }.favored(page)
        }
        .contextMenu {
            FavoriteButton(page: page)
            if let h = library.handout(one.id) { Button("Duplicate", systemImage: "plus.square.on.square") { library.duplicate(h) } }
            Button("Delete…", systemImage: "trash", role: .destructive) { deleting = .page(page) }
        } }
    }

    /// A favorite that is still a template.
    private func sampleTile(_ h: Handout) -> some View {
        link(.sample(h.id)) { HandoutTile(handout: h, note: "Template").favored(.handout(h.id)) }.contextMenu { FavoriteButton(page: .handout(h.id)) }
    }

    private func packTile(_ p: Pack) -> some View { setTile(p.id, p.name, p.pages, p.by) }
    private func clientTile(_ c: Client) -> some View { setTile(c.id, c.name, c.pages) }

    private func setTile(_ id: UUID, _ name: String, _ pages: [Client.Page], _ by: String = "") -> some View {
        asking(.set(id)) { link(.set(id)) {
            Tile(title: name, note: !by.isEmpty ? by : pages.isEmpty ? "Empty" : pages.count == 1 ? "1 item" : "\(pages.count) items") { if pages.isEmpty { EmptySheets() } else { Fan(sheets: library.sheets(pages), scale: 1.9) } }
        }
        .contextMenu { Button("Delete…", systemImage: "trash", role: .destructive) { deleting = .set(id) } } }
    }

    private func farewell(_ spot: Spot) -> String {
        switch spot {
        case .page(let p): library[p.id]?.key != nil ? "Delete this card, here and online? Printed codes will stop working." : "Delete “\(library[p.id]?.title ?? library.handout(p.id)?.name ?? "")”? This can't be undone."
        case .set(let id): library.client(id).map { Naming.client.farewell($0.name) } ?? Naming.pack.farewell(library.pack(id)?.name ?? "")
        case .starter(let id): "Delete “\(Starter.all.first { $0.id == id }?.name ?? "")”? You can bring it back from the foot of Packs."
        default: ""
        }
    }

    private func delete(_ spot: Spot) {
        switch spot {
        case .page(let p): Task { await library.delete(p.id) }
        case .set(let id): if let p = library.pack(id) { library.delete(p) } else if let c = library.client(id) { library.delete(c) }
        case .starter(let id): if let s = Starter.all.first(where: { $0.id == id }) { withAnimation(.settle) { library.hide(s) } }
        case .edit, .sample: break
        }
    }

    #if DEBUG
    /// The tests' pictures: `-show <screen>` opens there with made-up things.
    private func showForPictures() {
        switch UserDefaults.standard.string(forKey: "show") {
        case "piece": if let h = library.sheets.first(where: { $0.blocks.contains { $0.kind == .diagram } }) { library.show(.edit(h.id)) }
        case "handout", "dress": if let h = library.sheets.first { library.show(.edit(h.id)) }
        case "read", "pageprint", "fillin": if let h = library.sheets.first { go([.page(.handout(h.id))]) }
        case "card", "widget", "wallpaper", "print", "code", "send", "add": if let c = library.scanned.first { go([.page(.card(c.id))]) }
        case "looked", "lookcard":
            let edits = UserDefaults.standard.string(forKey: "show") == "looked", h = edits ? Template.pages(in: .glow)[4].copied() : Template.pages(in: .cut)[0].copied()
            library.keep(h)
            Task { await library.settle([.handout(h.id)]); library.show(edits ? .edit(h.id) : .page(.handout(h.id))) }
        case "edit", "lookdress":
            // the page editor, in the look Create wears
            let h = Template.copingCard.page(in: UserDefaults.standard.string(forKey: PageLook.chosen).flatMap(PageLook.init)).copied()
            library.keep(h)
            library.show(.edit(h.id))
        case "starter", "startersend": go([.starter(Starter.all[0].id)])
        case "sample": go([.starter(Starter.all[0].id), .sample(Starter.all[0].pages[2].id)])
        case "filled", "fill":
            var h = Template.pages[0].copied()
            if UserDefaults.standard.string(forKey: "show") == "filled" {
                h.blocks[0][answer: 0] = "My chest gets tight before a hard phone call, and I want to put it off"
                h.blocks[1][answer: 0] = "It has been fine before"
                h.blocks[3].items = ["Box breathing", "", ""]
            }
            if UserDefaults.standard.string(forKey: "show") == "filled" { h.filling = true }
            library.keep(h)
            library.show(.edit(h.id))
        case "typed", "typedwidget", "reader": if let c = library.cards.first(where: { $0.typed == true }) { go([.page(.handout(c.id))]) }
        case "pack", "through": if let p = library.packs.first { go([.set(p.id)]) }
        case "emptypack": if let p = library.packs.last { go([.set(p.id)]) }
        case "client": if let c = library.clients.first { go([.set(c.id)]) }
        default: break
        }
    }
    #endif
}

/// Somewhere in the library: a card or handout, its editor, a pack or client's set, or a pack
/// that comes with the app and a page in it.
enum Spot: Hashable { case page(Client.Page), edit(UUID), set(UUID), starter(UUID), sample(UUID) }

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

    var body: some View {
        Tile(title: handout.name, note: note) {
            (handout.style?.ground.color ?? .white).overlay(alignment: .top) { if let image = Drawn.now(handout, Drawn.small, library) ?? image { Image(uiImage: image).acrossTheTop() } }
        }
        .task(id: Drawn.Look(handout, library)) { if let made = await Drawn.picture(handout, Drawn.small, library) { image = made } }
    }
}

extension Image {
    /// As wide as it is given, whatever its height; what is too tall runs off the foot.
    func acrossTheTop() -> some View { resizable().scaledToFit().frame(maxWidth: .infinity).fixedSize(horizontal: false, vertical: true) }
}

/// A handout as the small sheet of paper it is.
struct HandoutPicture: View {
    @Environment(Library.self) private var library
    var handout: Handout
    @State private var image: UIImage?
    var body: some View {
        (handout.style?.ground.color ?? .white)
            .overlay(alignment: .top) { if let image = Drawn.now(handout, Drawn.small, library) ?? image { Image(uiImage: image).acrossTheTop() } }
            .aspectRatio(0.77, contentMode: .fit)
            .clipShape(.rect(cornerRadius: 3))
            .shadow(color: .black.opacity(0.18), radius: 4, y: 2)
            .accessibilityHidden(true)
            .task(id: Drawn.Look(handout, library)) { if let made = await Drawn.picture(handout, Drawn.small, library) { image = made } }
    }
}

/// A saved side, read again when the card changes.
struct CardPicture: View {
    var card: SavedCard
    var side: Side
    var taped = false
    /// How many pixels long it is read at: enough for a tile.
    var long: CGFloat = 640
    private struct Seen: Equatable { var changed: Date; var side: Side }
    @State private var image: UIImage?
    var body: some View {
        ZStack {
            if let image = Shown.now(Shelf.clean(card.id, side), long: long) ?? image ?? Shown.now(Shelf.clean(card.id, side), long: 640) {
                let picture = Image(uiImage: image).resizable().scaledToFit().clipShape(.rect(cornerRadius: 4)).shadow(color: .black.opacity(0.18), radius: 5, y: 2)
                if taped { picture.modifier(Taped(id: card.id)) } else { picture }
            } else { Color.clear }
        }
        .accessibilityLabel(side == .front ? card.title : "\(card.title), back")
        .task(id: Seen(changed: card.changed, side: side)) { let url = Shelf.clean(card.id, side), long = long; image = await Studio.off { Shown.read(url, long: long) } }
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
