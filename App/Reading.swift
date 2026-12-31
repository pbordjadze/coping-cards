import UIKit
import Vision

/// The words on a card, read on the phone: they name a new card, and let search find any of them.
enum Reading {
    /// Empty when there are none; nil when they couldn't be read, to try again another day.
    static func read(_ picture: URL) -> Found? {
        guard let image = UIImage(contentsOfFile: picture.path)?.cgImage else { return nil }
        let r = VNRecognizeTextRequest()
        r.recognitionLevel = .accurate
        r.usesLanguageCorrection = true
        r.automaticallyDetectsLanguage = true
        guard (try? VNImageRequestHandler(cgImage: image).perform([r])) != nil else { return nil }
        let lines = (r.results ?? []).compactMap { o in o.topCandidates(1).first.map { Line(text: $0.string, sure: $0.confidence, tall: o.boundingBox.height) } }
        return Found(all: lines.map(\.text).joined(separator: "\n"), title: title(lines))
    }

    struct Found: Sendable { var all: String; var title: String }
    struct Line { var text: String; var sure: Float; var tall: CGFloat }

    /// The biggest writing on the card, when it was read well enough to be a name.
    static func title(_ lines: [Line]) -> String {
        let fit = lines.filter { $0.sure >= 0.5 && $0.text.count <= 40 && $0.text.filter(\.isLetter).count >= 3 }
        guard let best = fit.max(by: { $0.tall < $1.tall })?.text.trimmingCharacters(in: .whitespacesAndNewlines) else { return "" }
        // hand lettering is often all capitals
        let calm = best == best.uppercased() ? best.lowercased() : best
        return calm.prefix(1).uppercased() + calm.dropFirst()
    }
}

extension Library {
    /// Reads a card's words, and names it by them if it has no name yet.
    func readWords(_ id: UUID) async {
        guard let card = self[id] else { return }
        let sides: [Side] = card.back == nil ? [.front] : [.front, .back]
        let read = await Studio.off { () -> [Reading.Found?] in sides.map { Reading.read(Shelf.clean(id, $0)) } }
        // changed or deleted meanwhile: that change has its own reading
        let found = read.compactMap { $0 }
        guard var now = self[id], now.front == card.front, now.back == card.back, found.count == sides.count else { return }
        now.words = found.map(\.all).joined(separator: "\n")
        if now.name.isEmpty { now.name = found[0].title }
        if now != self[id] { keep(now) }
    }

    /// Cards kept before their words were read.
    func readTheRest() async {
        for c in cards where c.words == nil { await readWords(c.id) }
    }
}
