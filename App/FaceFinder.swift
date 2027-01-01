import SwiftUI
import UIKit

/// The iPhone's own fonts, found by family, weight and slant. Apart from `Faces`' lists, so widgets have it too.
@MainActor enum Faces {
    static let here = Set(UIFont.familyNames)
    private static var found: [String: String] = [:]

    /// The family's own font nearest to a weight and slant.
    static func member(_ family: String, _ weight: Font.Weight, _ italic: Bool) -> String? {
        guard here.contains(family) else { return nil }
        let want: UIFont.Weight = switch weight { case .bold: .bold; case .semibold: .semibold; case .medium: .medium; case .black: .black; case .light: .light; default: .regular }
        let key = "\(family) \(want.rawValue) \(italic)"
        if let name = found[key] { return name }
        func far(_ name: String) -> CGFloat {
            guard let d = UIFont(name: name, size: 12)?.fontDescriptor else { return 99 }
            let traits = d.object(forKey: .traits) as? [UIFontDescriptor.TraitKey: Any], heavy = (traits?[.weight] as? NSNumber).map { CGFloat($0.doubleValue) } ?? 0
            return abs(heavy - want.rawValue) + (d.symbolicTraits.contains(.traitItalic) == italic ? 0 : 3) + (d.symbolicTraits.contains(.traitCondensed) ? 2 : 0)
        }
        let best = UIFont.fontNames(forFamilyName: family).min { far($0) < far($1) }
        found[key] = best
        return best
    }
}
