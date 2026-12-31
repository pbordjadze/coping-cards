import SwiftUI

/// Collections to work from: the app's own templates first, then the ones made or received here.
struct PacksView: View {
    @Environment(Library.self) private var library
    @State private var path: [Place] = []
    @State private var naming = false
    @State private var name = ""

    enum Place: Hashable { case templates, pack(UUID), page(Client.Page) }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 18, alignment: .top)], spacing: 26) {
                    NavigationLink(value: Place.templates) {
                        Tile(title: Template.pack, note: "\(Template.pages.count) to start from") { Fan(sheets: Template.pages.map(Fan.Sheet.handout), scale: 1.9) }
                    }
                    .buttonStyle(Pressable())
                    ForEach(library.packs) { pack in
                        NavigationLink(value: Place.pack(pack.id)) {
                            Tile(title: pack.name, note: pack.by) { Fan(sheets: library.sheets(pack.pages), scale: 1.9) }
                        }
                        .buttonStyle(Pressable())
                    }
                }
                .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 40)
            }
            .background(Theme.paper)
            .navigationTitle("Packs")
            .navigationDestination(for: Place.self) { place in
                switch place {
                case .templates: TemplatePackView { h in library.keep(h); path.append(.page(.handout(h.id))) }
                case .pack(let id): PackView(id: id) { path.append(.page($0)) }
                case .page(.card(let id)): CardView(id: id)
                case .page(.handout(let id)): HandoutView(id: id)
                }
            }
            .toolbar { ToolbarItem(placement: .primaryAction) { Button("New pack", systemImage: "plus") { naming = true } } }
        }
        .alert("New pack", isPresented: $naming) {
            TextField("Name", text: $name)
            Button("Add") {
                let pack = Pack(name: name.trimmingCharacters(in: .whitespaces))
                name = ""
                guard !pack.name.isEmpty else { return }
                library.keep(pack)
                path = [.pack(pack.id)]
            }
            Button("Cancel", role: .cancel) { name = "" }
        }
        #if DEBUG
        .onChange(of: library.filled, initial: true) { if library.filled, UserDefaults.standard.string(forKey: "show") == "pack", let p = library.packs.first { path = [.pack(p.id)] } }
        #endif
    }
}

/// Handouts under the type of material each one is.
struct ByMaterial<Item: View>: View {
    var handouts: [Handout]
    /// Cards, which come under coping cards.
    var cards: [SavedCard] = []
    var card: (SavedCard) -> AnyView = { _ in AnyView(EmptyView()) }
    @ViewBuilder var item: (Handout) -> Item

    var body: some View {
        ForEach(Genre.allCases) { m in
            let some = handouts.filter { $0.sort == m }, own = m == .cards ? cards : []
            if !some.isEmpty || !own.isEmpty {
                VStack(alignment: .leading, spacing: 16) {
                    GridHeading(text: m.rawValue)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 18, alignment: .top)], spacing: 26) {
                        ForEach(own) { card($0) }
                        ForEach(some) { item($0) }
                    }
                }
            }
        }
    }
}

/// The app's own templates. A tap makes one yours.
private struct TemplatePackView: View {
    var use: (Handout) -> Void
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                ByMaterial(handouts: Template.pages) { h in
                    Button { use(h.copied()) } label: { HandoutTile(handout: h).favored(.handout(h.id)) }.buttonStyle(Pressable()).contextMenu { FavoriteButton(page: .handout(h.id)) }
                }
            }
            .padding(20)
        }
        .background(Theme.paper)
        .navigationTitle(Template.pack)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// A pack made or received here.
private struct PackView: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    let id: UUID
    var open: (Client.Page) -> Void
    @State private var picking = false
    @State private var sending = false
    @State private var renaming = false
    @State private var deleting = false
    @State private var name = ""

    var body: some View {
        if let pack = library.pack(id) { page(pack) } else { Color.clear.onAppear { dismiss() } }
    }

    private func page(_ pack: Pack) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) { shelves(pack) }.padding(20)
        }
        .overlay {
            if pack.pages.isEmpty {
                ContentUnavailableView {
                    Text("Nothing here yet").font(.display(.title2))
                } description: { Text("Add cards and handouts from your library.") } actions: {
                    Button("Add") { picking = true }.buttonStyle(.glassProminent).tint(Theme.signature).controlSize(.large)
                }
            }
        }
        .background(Theme.paper)
        .navigationTitle(pack.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if !pack.pages.isEmpty {
                    Button("Add", systemImage: "plus") { picking = true }
                    Button("Share", systemImage: "square.and.arrow.up") { sending = true }
                }
                Menu("More", systemImage: "ellipsis") {
                    Button("Rename", systemImage: "pencil") { name = pack.name; renaming = true }
                    Button("Delete pack…", systemImage: "trash", role: .destructive) { deleting = true }
                }
                .confirmationDialog("Delete this pack? The cards and handouts stay in your library.", isPresented: $deleting, titleVisibility: .visible) {
                    Button("Delete", role: .destructive) { library.delete(pack) }
                }
            }
        }
        .sheet(isPresented: $picking) {
            PickView(title: "Add to the pack", taken: Set(library.pack(id)?.pages ?? [])) { p in
                guard var now = library.pack(id) else { return }
                if let i = now.pages.firstIndex(of: p) { now.pages.remove(at: i) } else { now.pages.append(p) }
                library.keep(now)
            }
        }
        .sheet(isPresented: $sending) { SendView(pages: pack.pages, name: pack.name, pack: pack) }
        .alert("Rename", isPresented: $renaming) {
            TextField("Name", text: $name)
            Button("Save") { var p = pack; p.name = name.trimmingCharacters(in: .whitespaces); if !p.name.isEmpty { library.keep(p) } }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func shelves(_ pack: Pack) -> some View {
        ByMaterial(handouts: library.handouts(in: pack.pages), cards: library.cards(in: pack.pages), card: { c in AnyView(tile(pack, .card(c.id)) { CardTile(card: c) }) }) { h in
            tile(pack, .handout(h.id)) { HandoutTile(handout: h) }
        }
    }

    private func tile(_ pack: Pack, _ p: Client.Page, @ViewBuilder _ label: () -> some View) -> some View {
        Button { open(p) } label: { label().favored(p) }
            .buttonStyle(Pressable())
            .contextMenu {
                FavoriteButton(page: p)
                if case .handout(let id) = p, let h = library.handout(id) {
                    Button("Make a copy to use", systemImage: "plus.square.on.square") { let copy = h.copied(); library.keep(copy); open(.handout(copy.id)) }
                    Picker("Type", selection: Binding { h.sort } set: { var now = h; now.material = $0; library.keep(now) }) { ForEach(Genre.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.menu)
                }
                Button("Take out of the pack", systemImage: "minus.circle") { var now = pack; now.pages.removeAll { $0 == p }; library.keep(now) }
            }
    }
}

extension Library {
    func handouts(in pages: [Client.Page]) -> [Handout] {
        pages.compactMap { p -> Handout? in
            guard case .handout(let id) = p else { return nil }
            return handout(id)
        }
    }

    func cards(in pages: [Client.Page]) -> [SavedCard] {
        pages.compactMap { p -> SavedCard? in
            guard case .card(let id) = p else { return nil }
            return self[id]
        }
    }

    /// The things named, for a fan of them.
    func sheets(_ pages: [Client.Page]) -> [Fan.Sheet] {
        pages.compactMap { p -> Fan.Sheet? in
            switch p {
            case .card(let id): self[id].map(Fan.Sheet.card)
            case .handout(let id): handout(id).map(Fan.Sheet.handout)
            }
        }
    }
}

/// The first few things in a set, fanned and taped together.
struct Fan: View {
    enum Sheet: Identifiable {
        case card(SavedCard), handout(Handout)
        var id: UUID { switch self { case .card(let c): c.id; case .handout(let h): h.id } }
    }
    var sheets: [Sheet]
    var scale: CGFloat = 1

    var body: some View {
        let some = Array(sheets.prefix(3).enumerated()), wide = 66 * scale, high = 60 * scale
        ZStack {
            ForEach(some.reversed(), id: \.element.id) { i, s in
                Group { switch s { case .card(let c): CardPicture(card: c, side: .front); case .handout(let h): HandoutPicture(handout: h) } }
                    .frame(width: wide, height: high)
                    .rotationEffect(.degrees([-3, 6, -9][i]))
                    .offset(x: [0, 7, -7][i] * scale, y: [4, 1, 1][i] * scale)
            }
            if let first = sheets.first { Tape(for: first.id).frame(width: 32 * scale, height: 10 * scale).rotationEffect(.degrees(-4)).offset(y: 5 * scale - tall(first) / 2) }
        }
        .accessibilityHidden(true)
    }

    /// How tall the top one is in its 66 by 60, so the tape holds its edge.
    private func tall(_ s: Sheet) -> CGFloat {
        guard case .card(let c) = s, c.front.upright == (c.front.turn % 2 == 1) else { return 60 * scale }
        return min(60, 66 / c.front.size.ratio) * scale
    }
}
