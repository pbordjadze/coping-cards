import SwiftUI
import UIKit

/// The lettering a page can use. A face is a name: one of the system's own three, as handouts first had them
/// ("Book", "Plain", "Soft"), or any font family on the iPhone.
@MainActor enum Faces {
    /// The ones that suit a handout, first in the list.
    static let picks: [String] = ["Avenir", "Avenir Next", "Helvetica Neue", "Futura", "Gill Sans", "Optima", "Verdana", "Georgia", "Palatino", "Baskerville", "Charter", "Hoefler Text", "Didot",
                                  "American Typewriter", "Courier New", "Chalkboard SE", "Noteworthy", "Bradley Hand", "Marker Felt", "Snell Roundhand", "Copperplate"].filter(here.contains)
    static let all: [String] = UIFont.familyNames.filter { !$0.hasPrefix(".") }.sorted()
    private static let here = Set(UIFont.familyNames)

    static func name(_ face: String) -> String {
        switch Handout.Letters(rawValue: face) { case .serif: "New York"; case .plain: "San Francisco"; case .rounded: "San Francisco Rounded"; case nil: face }
    }

    static func font(_ face: String, _ size: CGFloat, _ weight: Font.Weight = .regular, italic: Bool = false) -> Font {
        let letters = Handout.Letters(rawValue: face)
        if letters == nil, let name = member(face, weight, italic) { return Font.custom(name, fixedSize: size) }
        // a font from someone else's phone that isn't on this one
        let plain = Font.system(size: size, weight: weight, design: letters == .serif ? .serif : letters == .rounded ? .rounded : .default)
        return italic ? plain.italic() : plain
    }

    private static var found: [String: String] = [:]

    /// The family's own font nearest to a weight and slant.
    static func member(_ family: String, _ weight: Font.Weight, _ italic: Bool) -> String? {
        guard here.contains(family) else { return nil }
        let want: UIFont.Weight = switch weight { case .bold: .bold; case .semibold: .semibold; case .medium: .medium; default: .regular }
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

/// Every font, each written in itself.
struct FaceList: View {
    @Environment(\.dismiss) private var dismiss
    /// Nothing means the same as the rest of the page, where that is offered.
    @Binding var face: String?
    var same: String?
    @State private var search = ""

    var body: some View {
        List {
            if search.isEmpty {
                Section {
                    if let same { row(nil, same) }
                    ForEach(Handout.Letters.allCases, id: \.self) { row($0.rawValue, Faces.name($0.rawValue)) }
                    ForEach(Faces.picks, id: \.self) { row($0, $0) }
                }
            }
            Section(search.isEmpty ? "Every font on this iPhone" : "") {
                ForEach(Faces.all.filter { search.isEmpty ? !Faces.picks.contains($0) : $0.localizedStandardContains(search) }, id: \.self) { row($0, $0) }
            }
        }
        .searchable(text: $search, prompt: "Search fonts")
        .navigationTitle("Font")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ value: String?, _ name: String) -> some View {
        Button { face = value; dismiss() } label: {
            HStack {
                Text(name).font(value.map { Faces.font($0, 20) } ?? .body).foregroundStyle(Color.primary)
                Spacer()
                if face == value { Image(systemName: "checkmark").foregroundStyle(.tint) }
            }
        }
        .accessibilityAddTraits(face == value ? .isSelected : [])
    }
}
