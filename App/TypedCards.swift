import CardKit
import SwiftUI

/// Typed cards. A handout that is a card keeps a card beside it under the same id: its picture, drawn again whenever the
/// words change. That is all the widgets, wallpapers and codes ever see, so to them a typed card is like any other.
/// In packs, sets and favorites a typed card goes by its handout, which is what someone else can change too.
extension Library {
    var scanned: [SavedCard] { cards.filter { $0.typed != true } }
    /// The handouts that aren't cards.
    var sheets: [Handout] { handouts.filter { !$0.isCard } }

    func page(_ id: UUID) -> Client.Page { handout(id) != nil ? .handout(id) : .card(id) }

    /// Draws a typed card now, or a moment after the typing stops.
    func press(_ id: UUID, after wait: Duration = .zero) {
        let before = pressing[id]
        before?.cancel()
        pressing[id] = Task {
            await before?.value
            if wait > .zero { try? await Task.sleep(for: wait) }
            guard !Task.isCancelled, let h = handout(id), h.isCard, let face = Press.card(h), let clean = Pixels(face.image, long: 3600) else { return }
            guard await write(id, .front, photo: face.image, clean: clean) else { return }
            guard handout(id)?.isCard == true else { if self[id] == nil { Shelf.delete(id) }; return }
            // read only now: its style or its page online may have changed while the picture was written
            var card = self[id] ?? SavedCard(id: id, front: Self.finished(face.size, face.upright))
            card.front = Self.finished(face.size, face.upright)
            card.typed = true
            card.long = face.fits ? nil : true
            card.name = h.title
            card.made = h.made
            card.words = ([h.title] + h.blocks.flatMap(\.said)).filter { !$0.isEmpty }.joined(separator: "\n")
            // the pieces are counted afresh in a new picture
            card.leaving = []
            if keep(card, redraw: true) { tellWidgets() }
        }
    }

    /// Makes sure what is about to be sent or shown has its latest words.
    func settle(_ pages: [Client.Page]) async {
        for p in pages {
            guard case .handout(let id) = p, let h = handout(id), h.isCard else { continue }
            if self[id].map({ $0.changed < h.changed }) ?? true { press(id) }
            await pressing[id]?.value
        }
    }

    /// Typed cards from before they had a picture, or whose last words weren't drawn in time.
    func pressTheRest() async {
        await redrawOnce()
        await settle(handouts.filter(\.isCard).map { .handout($0.id) })
    }

    /// After the app's own tape and colour change, the typed cards that wear them are drawn again, once, so that a card's
    /// picture on a widget matches its page. Raise `palette` with the next change.
    private func redrawOnce() async {
        let palette = 2, key = "typedCardsPalette"
        guard UserDefaults.standard.integer(forKey: key) < palette else { return }
        for h in handouts where h.isCard && h.style == nil && h.tape == .moonlight && self[h.id] != nil {
            press(h.id)
            await pressing[h.id]?.value
        }
        UserDefaults.standard.set(palette, forKey: key)
    }
}

extension Handout {
    /// Whether it is a card, like the scanned ones, rather than a page.
    var isCard: Bool { material == .cards }
}

extension Press {
    struct Face { var image: UIImage; var size: CardSize; var upright: Bool; var fits: Bool }

    /// A handout on an index card: lying down if it is short, else standing, with the largest type that leaves room for it all.
    /// Past 480 wide its words would print under 7 points on a 3 by 5, too small to read.
    static func card(_ h: Handout) -> Face? {
        func laid(_ wide: CGFloat, across: CGFloat? = nil) -> some View {
            var dress = Dress(h, on: .phone)
            dress.wide = wide - 48
            return sheet(h, dress, wide, across: across, art: 0.24)
        }
        let look = h.style, ground = look?.ground.color ?? .white
        func tall(_ wide: CGFloat) -> CGFloat {
            var s = CGSize.zero
            ImageRenderer(content: laid(wide)).render { size, _ in s = size }
            return s.height
        }
        func face(_ wide: CGFloat, _ high: CGFloat, upright: Bool, fits: Bool, inside: CGFloat? = nil) -> Face? {
            let r = ImageRenderer(content: laid(inside ?? wide, across: wide).frame(width: wide, height: high, alignment: look == nil ? .center : .top).clipped().background(ground))
            r.scale = 1800 / max(wide, high)
            r.isOpaque = true
            return r.uiImage.map { Face(image: $0, size: .threeByFive, upright: upright, fits: fits) }
        }
        for wide: CGFloat in [390, 440, 500, 560] where tall(wide) <= wide * 0.6 { return face(wide, wide * 0.6, upright: false, fits: true) }
        for wide: CGFloat in [390, 420, 450, 480] where tall(wide) <= wide / 0.6 { return face(wide, wide / 0.6, upright: true, fits: true) }
        for wide: CGFloat in [800, 950, 1100, 1300, 1600] where tall(wide) <= wide / 0.6 { return face(wide, wide / 0.6, upright: true, fits: false) }
        // a great deal: all of it, on a card as large as it takes
        // (its art is as wide as the card, which was measured at 1600)
        let art = look.map { $0.height(0.24) + $0.footing } ?? 0, high = max((tall(1600) - art * 1600) / (1 - 0.6 * art), 1600 / 0.6)
        return face(high * 0.6, high, upright: true, fits: false, inside: 1600)
    }
}
