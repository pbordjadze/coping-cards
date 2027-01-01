import ImageIO
import SwiftUI

/// Pictures read from disk no larger than they are shown, and kept while there is room. A card's own picture is as large
/// as its print: a library of those, decoded whole, would be too much for a phone.
enum Shown {
    private static let kept: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.totalCostLimit = 120_000_000; return c }()

    /// A file written again is another picture.
    private static func key(_ url: URL, _ long: CGFloat) -> NSString? {
        guard let when = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date else { return nil }
        return "\(url.path) \(when.timeIntervalSinceReferenceDate) \(Int(long))" as NSString
    }

    /// The picture if it has been read already.
    static func now(_ url: URL, long: CGFloat) -> UIImage? { key(url, long).flatMap { kept.object(forKey: $0) } }

    /// The picture, decoded and ready to show, at most `long` pixels on its longer side.
    static func read(_ url: URL, long: CGFloat) -> UIImage? {
        guard let key = key(url, long) else { return nil }
        if let image = kept.object(forKey: key) { return image }
        let how = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceShouldCacheImmediately: true, kCGImageSourceThumbnailMaxPixelSize: Int(long)] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil), let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, how) else { return nil }
        let image = UIImage(cgImage: cg)
        kept.setObject(image, forKey: key, cost: cg.bytesPerRow * cg.height)
        return image
    }
}

/// Handouts' pictures, each drawn once and kept until the handout changes. Only the main thread can draw them, so they
/// take turns, with a breath between two for the scrolling.
@MainActor enum Drawn {
    /// Small, for tiles and fans; and as sharp as the screen, to read.
    static let small: CGFloat = 1.5, sharp: CGFloat = 3

    private final class Sheet {
        let handout: Handout, trims: Int, pictures: Int, image: UIImage
        init(_ h: Handout, _ trims: Int, _ pictures: Int, _ image: UIImage) { handout = h; self.trims = trims; self.pictures = pictures; self.image = image }
    }
    private static let kept: NSCache<NSString, Sheet> = { let c = NSCache<NSString, Sheet>(); c.totalCostLimit = 120_000_000; return c }()
    private static var turn: Task<UIImage?, Never>?

    private static func key(_ h: Handout, _ scale: CGFloat) -> NSString { "\(h.id) \(scale)" as NSString }

    /// What its picture depends on.
    struct Look: Equatable {
        var handout: Handout, trims: Int, pictures: Int
        @MainActor init(_ h: Handout, _ library: Library) {
            handout = h
            handout.made = .distantPast
            handout.changed = .distantPast
            trims = library.trims
            pictures = library.pictures
        }
    }

    /// The picture if it is drawn already; `old` takes one from before its last change.
    static func now(_ h: Handout, _ scale: CGFloat, _ library: Library, old: Bool = false) -> UIImage? {
        guard let s = kept.object(forKey: key(h, scale)) else { return nil }
        let look = Look(h, library)
        return old || (s.handout == look.handout && s.trims == look.trims && s.pictures == look.pictures) ? s.image : nil
    }

    static func picture(_ h: Handout, _ scale: CGFloat, _ library: Library) async -> UIImage? {
        if let image = now(h, scale, library) { return image }
        let before = turn
        let mine = Task { () -> UIImage? in
            _ = await before?.value
            try? await Task.sleep(for: .milliseconds(12))
            if Task.isCancelled { return nil }
            if let image = now(h, scale, library) { return image }
            let look = Look(h, library)
            guard let image = Press.picture(h, scale: scale) else { return nil }
            kept.setObject(Sheet(look.handout, look.trims, look.pictures, image), forKey: key(h, scale), cost: Int(image.size.width * scale * image.size.height * scale) * 4)
            return image
        }
        turn = mine
        return await withTaskCancellationHandler { await mine.value } onCancel: { mine.cancel() }
    }
}

/// Says what went wrong over whatever is in front: an alert that belongs to the library's screen can't be seen over a
/// sheet, and is lost when one is on its way out.
@MainActor func say(_ words: String) async {
    for _ in 0..<400 {
        try? await Task.sleep(for: .milliseconds(150))
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard var top = (scenes.first { $0.activationState == .foregroundActive })?.keyWindow?.rootViewController else { continue }
        var moving = false
        while let next = top.presentedViewController { if next.isBeingPresented || next.isBeingDismissed { moving = true }; top = next }
        if moving || top is UIAlertController { continue }
        let alert = UIAlertController(title: "Something went wrong", message: words, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        top.present(alert, animated: true)
        return
    }
}
