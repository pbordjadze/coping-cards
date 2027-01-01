import SwiftUI
import UIKit

/// The lettering a page can use. A face is a name: one of the system's own three, as handouts first had them
/// ("Book", "Plain", "Soft"), or any font family on the iPhone.
@MainActor extension Faces {
    /// The ones that suit a handout, first in the list.
    static let picks: [String] = ["Avenir", "Avenir Next", "Helvetica Neue", "Futura", "Gill Sans", "Optima", "Verdana", "Georgia", "Palatino", "Baskerville", "Charter", "Hoefler Text", "Didot",
                                  "American Typewriter", "Courier New", "Chalkboard SE", "Noteworthy", "Bradley Hand", "Marker Felt", "Snell Roundhand", "Copperplate"].filter(here.contains)
    static let all: [String] = UIFont.familyNames.filter { !$0.hasPrefix(".") }.sorted()

    static func name(_ face: String) -> String {
        switch Handout.Letters(rawValue: face) { case .serif: "New York"; case .plain: "San Francisco"; case .rounded: "San Francisco Rounded"; case nil: face }
    }

    /// From one line of writing to the next, as it is set on the page.
    static func advance(_ face: String, _ size: CGFloat, bold: Bool, italic: Bool) -> CGFloat {
        let letters = Handout.Letters(rawValue: face)
        var font = UIFont.systemFont(ofSize: size, weight: bold ? .bold : .regular)
        if letters == nil, let name = member(face, bold ? .bold : .regular, italic), let own = UIFont(name: name, size: size) { font = own } else if let d = font.fontDescriptor.withDesign(letters == .serif ? .serif : letters == .rounded ? .rounded : .default) { font = UIFont(descriptor: d, size: size) }
        func tall(_ s: String) -> CGFloat { NSAttributedString(string: s, attributes: [.font: font]).boundingRect(with: CGSize(width: 1000, height: 1000), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height }
        return tall("g\ng") - tall("g")
    }

    /// A font that grows with the phone's text size, for a screen and not a page.
    static func grown(_ face: String, _ size: CGFloat, _ style: Font.TextStyle, _ weight: Font.Weight) -> Font { member(face, weight, false).map { .custom($0, size: size, relativeTo: style) } ?? .system(style, weight: weight) }

    /// How wide words are on one line.
    static func wide(_ words: String, _ face: String, _ size: CGFloat, _ weight: Font.Weight) -> CGFloat {
        let font = (Handout.Letters(rawValue: face) == nil ? member(face, weight, false) : nil).flatMap { UIFont(name: $0, size: size) } ?? .systemFont(ofSize: size, weight: .bold)
        return (words as NSString).size(withAttributes: [.font: font]).width
    }

    static func font(_ face: String, _ size: CGFloat, _ weight: Font.Weight = .regular, italic: Bool = false) -> Font {
        let letters = Handout.Letters(rawValue: face)
        if letters == nil, let name = member(face, weight, italic) { return Font.custom(name, fixedSize: size) }
        // a font from someone else's phone that isn't on this one
        let plain = Font.system(size: size, weight: weight, design: letters == .serif ? .serif : letters == .rounded ? .rounded : .default)
        return italic ? plain.italic() : plain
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
