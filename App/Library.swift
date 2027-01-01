import CardKit
import SwiftUI
import WidgetKit

/// The slow work, away from the screen.
enum Studio {
    /// Enough to choose a look by, quickly.
    static let long = 1800
    /// As much of a photo as is ever read: a 48-megapixel one, a little reduced.
    static let photoLong: CGFloat = 6000

    static func off<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await Task.detached(priority: .userInitiated, operation: work).value
    }

    /// Finds the card, or starts from most of the photo for the person to drag.
    static func find(_ photo: Pixels) -> (scan: Scanned, sure: Bool) {
        let found = Scan.detect(photo)
        let quad = found?.quad ?? [Point(0.08, 0.08), Point(0.92, 0.08), Point(0.92, 0.92), Point(0.08, 0.92)]
        let g = Scan.guessSize(quad, width: photo.width, height: photo.height)
        var s = Scanned(quad: quad, size: g.size, upright: g.upright)
        s.paper = Scan.suggestedPaper(straighten(photo, s))
        return (s, found?.sure ?? false)
    }

    /// `full` keeps all the photo's detail, for the card that is saved.
    static func straighten(_ photo: Pixels, _ s: Scanned, full: Bool = false) -> Pixels {
        Scan.straighten(photo, s.quad, size: s.size, long: full ? Scan.fullLong(s.quad, width: photo.width, height: photo.height) : long, upright: s.upright).turned(s.turn)
    }

    static func clean(_ flat: Pixels, _ s: Scanned) -> Pixels {
        let out = Scan.clean(flat, look: s.look, paper: s.unruled ? .white : s.paper, bright: s.bright, colour: s.colour, evened: s.evened).image
        return s.unruled ? Scan.unruled(out) : out
    }

    /// The card as the decorations need it: clean, on white, whatever look the person chose for the picture.
    static func kit(_ card: SavedCard) -> Kit? {
        guard let photo = UIImage(contentsOfFile: Shelf.photo(card.id, .front).path).flatMap({ Pixels($0, long: 3000) }) else { return nil }
        // drawn by the app, so there is no light to even out, and its paper may be any colour
        if card.typed == true { return Kit(card: photo, leaving: card.leaving) }
        var s = card.front
        s.look = .clean
        s.paper = .white
        return Kit(card: clean(straighten(photo, s), s), leaving: card.leaving)
    }

    /// Draws the widgets ahead of time: a widget has little memory of its own to do it with.
    static func drawWidgets(_ kit: Kit, _ card: SavedCard) {
        for face in WidgetFace.allCases {
            for shape in WidgetShape.allCases {
                let at = Shelf.widget(card.id, face, shape)
                if kit.faces.contains(face) { try? kit.widget(face, shape, card.style).image.pngData()?.write(to: at, options: .atomic) } else { try? FileManager.default.removeItem(at: at) }
            }
        }
        // what a handout borrows from the card
        keep(kit.trim(width: 1600)?.image.pngData(), at: Shelf.trim(card.id))
        keep(kit.accent.flatMap { try? JSONEncoder().encode($0) }, at: Shelf.accent(card.id))
        try? kit.lockWidget().image.pngData()?.write(to: Shelf.lockWidget(card.id), options: .atomic)
    }
}

extension Studio {
    private static func keep(_ data: Data?, at url: URL) {
        if let data { try? data.write(to: url, options: .atomic) } else { try? FileManager.default.removeItem(at: url) }
    }
}

@MainActor @Observable
final class Library {
    private(set) var cards = Shelf.cards()
    private(set) var handouts: [Handout] = Papers.read("handouts")
    private(set) var clients: [Client] = Papers.read("clients")
    private(set) var packs: [Pack] = Papers.read("packs")
    /// Cards, handouts and templates kept close, the latest first.
    private(set) var favorites: [Client.Page] = Papers.read("favorites")
    private var hidden: [UUID] = Papers.read("hidden") { didSet { try? Papers.write(hidden, "hidden") } }
    /// Goes up when a card's trim has been drawn again, for the handouts that wear it.
    private(set) var trims = 0
    var problem: String?
    /// The tab in front.
    var place = HomeView.Place.first
    /// Where the library should open next: what was just made, or what a widget was tapped for.
    var asked: Spot?
    func show(_ spot: Spot) { place = .library; asked = spot }
    /// A card or handout just begun, open over the app until it is kept or let go.
    struct Making: Identifiable { var id: UUID }
    var making: Making?
    func make(_ h: Handout) { editing = h.id; keep(h); making = Making(id: h.id) }
    /// The page being typed on. Its card is drawn when it is left: drawing holds up the typing.
    @ObservationIgnored var editing: UUID?
    /// Typed cards being drawn; see TypedCards.
    @ObservationIgnored var pressing: [UUID: Task<Void, Never>] = [:]
    /// The latest drawing asked for each card, so an older one can't land on top of it.
    private var drawing: [UUID: Task<Void, Never>] = [:]

    subscript(id: UUID) -> SavedCard? { cards.first { $0.id == id } }

    /// Keeps a change to a card; its widgets follow when what they show changed.
    @discardableResult func keep(_ card: SavedCard, redraw: Bool = false) -> Bool {
        var card = card
        let old = self[card.id]
        card.changed = .now
        do { try Shelf.write(card) } catch { problem = "This card couldn't be saved. \(error.localizedDescription)"; return false }
        if let i = cards.firstIndex(where: { $0.id == card.id }) { cards[i] = card } else { cards.insert(card, at: 0) }
        if redraw || old?.front != card.front || old?.style != card.style || old?.leaving != card.leaving { dress(card) } else if old?.name != card.name { WidgetCenter.shared.reloadAllTimelines() }
        return true
    }

    /// Keeps a scanned side: the photo it came from and the clean picture.
    @discardableResult func keep(_ card: SavedCard, _ side: Side, photo: UIImage, clean: Pixels) async -> Bool {
        guard await write(card.id, side, photo: photo, clean: clean), keep(card, redraw: true) else { return false }
        Task { await readWords(card.id) }
        return true
    }

    func write(_ id: UUID, _ side: Side, photo: UIImage, clean: Pixels) async -> Bool {
        await Studio.off { () -> Bool in
            try? FileManager.default.createDirectory(at: Shelf.folder(id), withIntermediateDirectories: true)
            guard let a = photo.jpegData(compressionQuality: 0.95), let b = clean.image.jpegData(compressionQuality: 0.95) else { return false }
            do {
                try a.write(to: Shelf.photo(id, side), options: .atomic)
                try b.write(to: Shelf.clean(id, side), options: .atomic)
                return true
            } catch { return false }
        }
    }

    private func dress(_ card: SavedCard) {
        let before = drawing[card.id]
        drawing[card.id] = Task { [weak self] in
            _ = await before?.value
            // changed again meanwhile: the later one draws
            guard let now = self?[card.id], now.front == card.front, now.style == card.style, now.leaving == card.leaving else { return }
            await Studio.off { if let kit = Studio.kit(card) { Studio.drawWidgets(kit, card) } }
            self?.trims += 1
            // typed cards that wear its tape
            self?.handouts.filter { $0.isCard && $0.dress == card.id }.forEach { self?.press($0.id) }
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    /// Deletes a card, and the handout it was typed as.
    func delete(_ card: SavedCard) async {
        guard await forget(card) else { return }
        if card.typed == true, let h = handout(card.id) { drop(h) }
    }

    /// Lets go of a card and its web page. False when it is still online, and so was kept; or, when only its handout
    /// stopped being a card, if that was changed back meanwhile.
    @discardableResult private func forget(_ card: SavedCard, unlessCard: Bool = false) async -> Bool {
        func back() -> Bool { unlessCard && handout(card.id)?.isCard == true }
        if back() { return false }
        // a drawing under way would bring it back
        pressing[card.id]?.cancel()
        await pressing[card.id]?.value
        do { try await Online.remove(card) } catch {
            problem = "It's still online, so it wasn't deleted. \(error.localizedDescription)"
            return false
        }
        await drawing[card.id]?.value
        if back() { return false }
        drawing[card.id] = nil
        Shelf.delete(card.id)
        cards.removeAll { $0.id == card.id }
        for i in handouts.indices {
            handouts[i].blocks.removeAll { $0.card == card.id }
            if handouts[i].dress == card.id { handouts[i].dress = nil }
        }
        for i in clients.indices { clients[i].pages.removeAll { $0 == .card(card.id) } }
        for i in packs.indices { packs[i].pages.removeAll { $0 == .card(card.id) } }
        favorites.removeAll { $0 == .card(card.id) }
        write()
        WidgetCenter.shared.reloadAllTimelines()
        return true
    }

    // MARK: Handouts, clients and packs

    /// Counts changes to pictures on handouts, which are files beside them.
    var pictures = 0

    func handout(_ id: UUID) -> Handout? { handouts.first { $0.id == id } }
    /// For sending: a ready-made page goes by its id too, without being in the library.
    func anyHandout(_ id: UUID) -> Handout? { handout(id) ?? Template.find(id) }
    func client(_ id: UUID) -> Client? { clients.first { $0.id == id } }

    func keep(_ handout: Handout) {
        var handout = handout
        handout.changed = .now
        // a printed code opens it, so it stays a card until it is taken offline
        if self[handout.id]?.key != nil { handout.material = .cards }
        if let i = handouts.firstIndex(where: { $0.id == handout.id }) { handouts[i] = handout } else { handouts.insert(handout, at: 0) }
        write()
        if handout.isCard { if editing != handout.id { press(handout.id, after: self[handout.id] == nil ? .zero : .milliseconds(900)) } } else if let card = self[handout.id] { Task { await forget(card, unlessCard: true) } }
    }

    func keep(_ client: Client) {
        if let i = clients.firstIndex(where: { $0.id == client.id }) { clients[i] = client } else { clients.append(client) }
        clients.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        write()
    }

    func delete(_ handout: Handout) { if let card = self[handout.id] { Task { await delete(card) } } else { drop(handout) } }

    private func drop(_ handout: Handout) {
        handouts.removeAll { $0.id == handout.id }
        for i in clients.indices { clients[i].pages.removeAll { $0 == .handout(handout.id) } }
        for i in packs.indices { packs[i].pages.removeAll { $0 == .handout(handout.id) } }
        favorites.removeAll { $0 == .handout(handout.id) }
        if write() { Papers.drop(handout.blocks) }
    }

    func favor(_ page: Client.Page) {
        if let i = favorites.firstIndex(of: page) { favorites.remove(at: i) } else { favorites.insert(page, at: 0) }
        write()
    }

    func pack(_ id: UUID) -> Pack? { packs.first { $0.id == id } }

    func keep(_ pack: Pack) {
        if let i = packs.firstIndex(where: { $0.id == pack.id }) { packs[i] = pack } else { packs.append(pack) }
        write()
    }

    /// The packs that come with the app, without the ones deleted here.
    var starters: [Starter] { Starter.all.filter { !hidden.contains($0.id) } }
    var someHidden: Bool { !hidden.isEmpty }
    func hide(_ s: Starter) { hidden.append(s.id) }
    func restoreStarters() { hidden = [] }

    /// Lets go of the pack; what is in it stays in the library.
    func delete(_ pack: Pack) {
        packs.removeAll { $0.id == pack.id }
        write()
    }

    func delete(_ client: Client) {
        clients.removeAll { $0.id == client.id }
        write()
    }

    /// The packs that hold cards, and the favorites, for the widget that turns through them.
    func tellWidgets() {
        func cards(_ pages: [Client.Page]) -> [UUID] { pages.map(\.id).filter { self[$0] != nil } }
        let sets = ([CardSet(id: CardSet.favorites, name: "Favorites", cards: cards(favorites))] + packs.map { CardSet(id: $0.id, name: $0.name, cards: cards($0.pages)) }).filter { !$0.cards.isEmpty }
        guard sets != CardSet.all() else { return }
        CardSet.write(sets)
        WidgetCenter.shared.reloadTimelines(ofKind: "set")
    }

    @discardableResult private func write() -> Bool {
        do {
            try Papers.write(handouts, "handouts")
            try Papers.write(clients, "clients")
            try Papers.write(packs, "packs")
            try Papers.write(favorites, "favorites")
            tellWidgets()
            return true
        } catch { problem = "That couldn't be saved. \(error.localizedDescription)"; return false }
    }

    /// Turns true once the made-up things for the tests' pictures are in.
    private(set) var filled = false

    #if DEBUG
    /// The tests' pictures (`-show <screen>`) start with a sample card, a handout in its trim, and a client.
    func fillForPictures() async {
        guard UserDefaults.standard.string(forKey: "show") != nil, !filled else { return }
        if UserDefaults.standard.string(forKey: "show") == "empty" { return }
        if cards.isEmpty, let sample = NewScan.sample, let photo = Pixels(sample.photo, long: 3000) {
            let (s, clean) = await Studio.off { let s = Studio.find(photo).scan; return (s, Studio.clean(Studio.straighten(photo, s), s)) }
            let card = SavedCard(name: "Box breathing", front: s)
            await keep(card, .front, photo: sample.photo, clean: clean)
            for t in [Template.senses, .both, .copingCard, .thoughts] { var h = t.page; if t != .thoughts { h.dress = card.id }; keep(h) }
            keep(Client(name: "J.", pages: [.card(card.id)] + handouts.prefix(2).map { .handout($0.id) }))
            keep(Client(name: "Sunflower", pages: [.card(card.id)]))
            favor(.card(card.id))
            favor(.handout(handouts[0].id))
            keep(Pack(name: "Calm down kit", pages: [.card(card.id)] + handouts.suffix(2).map { .handout($0.id) }))
            keep(Pack(name: "Mine"))
            await drawing[card.id]?.value
            await pressTheRest()
        }
        filled = true
    }
    #endif
}
