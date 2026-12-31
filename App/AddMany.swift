import CardKit
import PhotosUI
import SwiftUI

extension Library {
    enum Added { case kept, unsure, unread, full }

    /// A photo straight to a finished card, when the card in it is plain to see.
    func add(_ photo: UIImage) async -> Added {
        let made = await Studio.off { () -> (Scanned, Pixels)?? in
            guard let p = Pixels(photo, long: Studio.photoLong) else { return nil }
            let found = Studio.find(p)
            guard found.sure else { return .some(nil) }
            return (found.scan, Studio.clean(Studio.straighten(p, found.scan, full: true), found.scan))
        }
        guard let read = made else { return .unread }
        guard let (scan, clean) = read else { return .unsure }
        return await keep(SavedCard(front: scan), .front, photo: photo, clean: clean) ? .kept : .full
    }
}

extension PhotosPickerItem {
    func photo() async -> UIImage? { (try? await loadTransferable(type: Data.self)).flatMap { UIImage(data: $0) } }
}

/// How far along a pile of photos is.
struct Pile: Equatable { var done = 0; var of: Int }

struct PileView: View {
    var pile: Pile
    var body: some View {
        GemWait(words: "Card \(min(pile.done + 1, pile.of)) of \(pile.of)")
            .padding(.horizontal, 26).padding(.vertical, 20)
            .glassEffect(.regular, in: .rect(cornerRadius: Theme.corner))
            .padding(.bottom, 20)
            .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}
