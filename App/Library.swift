import CardKit
import SwiftUI
import WidgetKit

/// The slow work, away from the screen.
enum Studio {
    static let long = 1800

    static func off<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await Task.detached(priority: .userInitiated, operation: work).value
    }

    /// Finds the card, or starts from most of the photo for the person to drag.
    static func find(_ photo: Pixels) -> (scan: Scanned, sure: Bool) {
        let found = Scan.detect(photo)
        let quad = found?.quad ?? [Point(0.08, 0.08), Point(0.92, 0.08), Point(0.92, 0.92), Point(0.08, 0.92)]
        let g = Scan.guessSize(quad, width: photo.width, height: photo.height)
        return (Scanned(quad: quad, size: g.size, upright: g.upright), found?.sure ?? false)
    }

    static func straighten(_ photo: Pixels, _ s: Scanned) -> Pixels {
        Scan.straighten(photo, s.quad, size: s.size, long: long, upright: s.upright).turned(s.turn)
    }

    static func clean(_ flat: Pixels, _ s: Scanned) -> Pixels {
        let out = Scan.clean(flat, look: s.look, paper: s.unruled ? .white : s.paper, bright: s.bright, colour: s.colour).image
        return s.unruled ? Scan.unruled(out) : out
    }

    /// The card as the decorations need it: clean, on white, whatever look the person chose for the picture.
    static func kit(_ card: SavedCard) -> Kit? {
        guard let photo = UIImage(contentsOfFile: Shelf.photo(card.id, .front).path).flatMap({ Pixels($0, long: 3000) }) else { return nil }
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
        if let lock = kit.lockWidget() { try? lock.image.pngData()?.write(to: Shelf.lockWidget(card.id), options: .atomic) } else { try? FileManager.default.removeItem(at: Shelf.lockWidget(card.id)) }
    }
}

@MainActor @Observable
final class Library {
    private(set) var cards = Shelf.cards()
    var problem: String?
    /// The latest drawing asked for each card, so an older one can't land on top of it.
    private var drawing: [UUID: Task<Void, Never>] = [:]

    subscript(id: UUID) -> SavedCard? { cards.first { $0.id == id } }

    /// Keeps a change to a card; its widgets follow when what they show changed.
    func keep(_ card: SavedCard) {
        var card = card
        let old = self[card.id]
        card.changed = .now
        do { try Shelf.write(card) } catch { problem = "This card couldn't be saved. \(error.localizedDescription)"; return }
        if let i = cards.firstIndex(where: { $0.id == card.id }) { cards[i] = card } else { cards.insert(card, at: 0) }
        if old?.front != card.front || old?.style != card.style || old?.leaving != card.leaving { dress(card) } else if old?.name != card.name { WidgetCenter.shared.reloadAllTimelines() }
    }

    /// Keeps a scanned side: the photo it came from and the clean picture.
    func keep(_ card: SavedCard, _ side: Side, photo: UIImage, clean: Pixels) async {
        let id = card.id
        let done = await Studio.off { () -> Bool in
            try? FileManager.default.createDirectory(at: Shelf.folder(id), withIntermediateDirectories: true)
            guard let a = photo.jpegData(compressionQuality: 0.9), let b = clean.image.jpegData(compressionQuality: 0.92) else { return false }
            do {
                try a.write(to: Shelf.photo(id, side), options: .atomic)
                try b.write(to: Shelf.clean(id, side), options: .atomic)
                return true
            } catch { return false }
        }
        guard done else { problem = "This card couldn't be saved. Is the iPhone full?"; return }
        keep(card)
    }

    private func dress(_ card: SavedCard) {
        let before = drawing[card.id]
        drawing[card.id] = Task { [weak self] in
            _ = await before?.value
            // changed again meanwhile: the later one draws
            guard self?[card.id]?.changed == card.changed else { return }
            await Studio.off { if let kit = Studio.kit(card) { Studio.drawWidgets(kit, card) } }
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    func delete(_ card: SavedCard) async {
        if let key = card.key {
            do { try await Online.remove(key: key) } catch let e as Online.Failure where e.status == 404 {} catch {
                problem = "It's still online, so it wasn't deleted. \(error.localizedDescription)"
                return
            }
        }
        await drawing[card.id]?.value
        drawing[card.id] = nil
        Shelf.delete(card.id)
        cards.removeAll { $0.id == card.id }
        WidgetCenter.shared.reloadAllTimelines()
    }
}
