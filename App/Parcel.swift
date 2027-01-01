import CardKit
import SwiftUI
import UniformTypeIdentifiers

/// Cards and handouts in one file, for someone who has the app too: they can keep them, and make their own
/// wallpapers and widgets. It holds the finished pictures, never the photos they came from, nor who it was made for.
struct Parcel: Codable, Identifiable {
    struct Card: Codable { var id: UUID; var name: String; var size: CardSize; var upright: Bool; var style: Style; var front: Data; var back: Data?; var backUpright: Bool? }

    /// The file's own name for its type; declared in project.yml.
    static let kind = "copingset"
    /// More than any real set; a file past it isn't read.
    private static let most = 200_000_000

    var id = UUID()
    var version = 1
    var cards: [Card] = []
    var handouts: [Handout] = []
    /// Handouts' own pictures, by block.
    var pictures: [String: Data] = [:]
    /// The pack they make up, if they were sent as one.
    var pack: Pack?

    /// One card, as its page online holds it.
    init(_ card: Card) { cards = [card] }

    @MainActor init(_ pages: [Client.Page], _ library: Library, pack: Pack? = nil) {
        self.pack = pack
        // signed as their handouts are, unless someone else made it
        if self.pack?.by.isEmpty == true { self.pack?.by = UserDefaults.standard.string(forKey: Press.footKey) ?? "" }
        var wanted: [UUID] = []
        for p in pages {
            switch p {
            case .card(let id): wanted.append(id)
            case .handout(let id):
                guard let h = library.handout(id) else { continue }
                handouts.append(h)
                wanted += h.blocks.compactMap(\.card) + (h.dress.map { [$0] } ?? [])
                for b in h.blocks where b.kind == .picture || b.kind == .drawing { pictures[b.id.uuidString] = try? Data(contentsOf: Papers.picture(b.id)) }
            }
        }
        var done: Set<UUID> = []
        for id in wanted where done.insert(id).inserted {
            guard let c = library[id], let front = try? Data(contentsOf: Shelf.clean(id, .front)) else { continue }
            cards.append(Card(id: id, name: c.name, size: c.front.size, upright: c.front.upright != (c.front.turn % 2 == 1), style: c.style, front: front,
                              back: c.back == nil ? nil : try? Data(contentsOf: Shelf.clean(id, .back)), backUpright: c.back.map { $0.upright != ($0.turn % 2 == 1) }))
        }
    }

    @MainActor func write(named name: String) -> URL? {
        let coder = PropertyListEncoder()
        coder.outputFormat = .binary
        let at = Press.file(name, Self.kind)
        guard let data = try? coder.encode(self), (try? data.write(to: at, options: .atomic)) != nil else { return nil }
        return at
    }

    static func read(_ url: URL) -> Parcel? {
        let opened = url.startAccessingSecurityScopedResource()
        defer { if opened { url.stopAccessingSecurityScopedResource() } }
        guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < most, let data = try? Data(contentsOf: url) else { return nil }
        guard let p = try? PropertyListDecoder().decode(Parcel.self, from: data), p.version == 1, p.cards.count + p.handouts.count > 0 else { return nil }
        return p
    }
}

extension Library {
    /// Adds what came in a parcel, everything under a new id so nothing already here is touched.
    func add(_ parcel: Parcel) async -> Bool {
        var known: [UUID: UUID] = [:]
        for c in parcel.cards {
            guard let front = Self.picture(c.front) else { continue }
            var card = SavedCard(name: String(c.name.prefix(200)), front: Self.finished(c.size, c.upright))
            card.style = c.style
            guard await keep(card, .front, photo: front.image, clean: front) else { return false }
            if let data = c.back, let back = Self.picture(data) {
                card.back = Self.finished(c.size, c.backUpright ?? c.upright)
                guard await keep(card, .back, photo: back.image, clean: back) else { return false }
            }
            known[c.id] = card.id
        }
        var pages: [UUID: UUID] = [:]
        for var h in parcel.handouts {
            let was = h.id
            h.id = UUID()
            pages[was] = h.id
            h.dress = h.dress.flatMap { known[$0] }
            var blocks: [Block] = []
            for var b in h.blocks {
                let old = b.id.uuidString
                b.id = UUID()
                b.rows = min(max(b.rows, 0), 40)
                b.size = b.size.map { min(max($0, 0.5), 3) }
                b.items = Array(b.items.prefix(60))
                if b.kind == .card { b.card = b.card.flatMap { known[$0] }; if b.card == nil { continue } }
                if b.kind == .picture || b.kind == .drawing {
                    guard let png = parcel.pictures[old].flatMap(UIImage.init(data:))?.pngData(), (try? png.write(to: Papers.picture(b.id), options: .atomic)) != nil else { continue }
                }
                blocks.append(b)
            }
            h.blocks = blocks
            keep(h)
        }
        if var pack = parcel.pack {
            pack.id = UUID()
            pack.name = String(pack.name.prefix(200))
            pack.by = String(pack.by.prefix(200))
            pack.pages = pack.pages.compactMap { p -> Client.Page? in
                switch p {
                case .card(let id): known[id].map(Client.Page.card)
                case .handout(let id): pages[id].map(Client.Page.handout)
                }
            }
            keep(pack)
        }
        return true
    }

    private nonisolated static func picture(_ data: Data) -> Pixels? { UIImage(data: data).flatMap { Pixels($0, long: 3600) } }

    /// A card that arrives finished: the whole picture, shown as it is.
    private nonisolated static func finished(_ size: CardSize, _ upright: Bool) -> Scanned {
        var s = Scanned(quad: Art.whole, size: size, upright: upright)
        s.evened = true
        return s
    }
}

/// What someone sent, before it is kept.
struct ParcelView: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    let parcel: Parcel
    @State private var adding = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 18, alignment: .top)], spacing: 24) {
                        ForEach(parcel.cards, id: \.id) { c in
                            Tile(title: c.name.isEmpty ? "Untitled card" : c.name) { if let p = UIImage(data: c.front) { Image(uiImage: p).resizable().scaledToFit().clipShape(.rect(cornerRadius: 4)).padding(16) } }
                        }
                        ForEach(parcel.handouts) { h in Tile(title: h.name) { Image(systemName: "doc.text").font(.largeTitle).foregroundStyle(.tint) } }
                    }
                    Text("Once they're in your library, you can make wallpapers and widgets from the cards.").font(.footnote).foregroundStyle(Theme.quiet).multilineTextAlignment(.center)
                }
                .padding(20)
            }
            .background(Theme.paper)
            .navigationTitle(parcel.pack?.name ?? "Sent to you")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Not now", systemImage: "xmark") { dismiss() }.disabled(adding) } }
            .safeAreaInset(edge: .bottom) {
                Button {
                    adding = true
                    Task {
                        if await library.add(parcel) { dismiss() } else { adding = false; library.problem = "These couldn't be saved. Is the iPhone full?" }
                    }
                } label: { Group { if adding { GemWait() } else { Text("Add to my library").font(.headline) } }.frame(minWidth: 200, minHeight: 28) }
                    .buttonStyle(.glassProminent).tint(Theme.signature).controlSize(.large).disabled(adding).padding(.bottom, 8)
            }
        }
        .interactiveDismissDisabled(adding)
    }
}
