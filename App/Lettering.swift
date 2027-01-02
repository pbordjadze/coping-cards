import SwiftUI
import UIKit

/// Avenir, the app's one family of letters, at the system's own text sizes, which grow with the reader's. Its weights have
/// names of their own: Roman, Medium, Heavy and Black.
enum Lettering {
    static func name(_ weight: Font.Weight) -> String {
        switch weight { case .medium: "Avenir-Medium"; case .semibold, .bold: "Avenir-Heavy"; case .heavy, .black: "Avenir-Black"; default: "Avenir-Roman" }
    }

    /// The size of each of the system's text styles, before the reader's own setting.
    static func size(_ style: Font.TextStyle) -> CGFloat {
        switch style { case .largeTitle: 34; case .title: 28; case .title2: 22; case .title3: 20; case .callout: 16; case .subheadline: 15; case .footnote: 13; case .caption: 12; case .caption2: 11; default: 17 }
    }

    /// The bars, which SwiftUI leaves to UIKit: titles, their buttons, tabs, and switches between two or three things.
    @MainActor static func dress() {
        func letters(_ size: CGFloat, _ weight: Font.Weight, _ style: UIFont.TextStyle? = nil) -> [NSAttributedString.Key: Any] {
            guard let font = UIFont(name: name(weight), size: size) else { return [:] }
            return [.font: style.map { UIFontMetrics(forTextStyle: $0).scaledFont(for: font) } ?? font]
        }
        UINavigationBar.appearance().largeTitleTextAttributes = letters(34, .bold, .largeTitle)
        UINavigationBar.appearance().titleTextAttributes = letters(17, .semibold, .headline)
        UIBarButtonItem.appearance().setTitleTextAttributes(letters(17, .medium), for: .normal)
        UITabBarItem.appearance().setTitleTextAttributes(letters(10, .semibold), for: .normal)
        UISegmentedControl.appearance().setTitleTextAttributes(letters(14, .medium), for: .normal)
        UISegmentedControl.appearance().setTitleTextAttributes(letters(14, .bold), for: .selected)
        UISearchTextField.appearance().font = letters(17, .regular, .body)[.font] as? UIFont
    }
}

extension Section where Parent == AnyView, Footer == EmptyView, Content: View {
    /// A list's section, its name in the app's letters: the system's own way keeps its plain font.
    init(named name: String, @ViewBuilder content: () -> Content) {
        self.init(content: content, header: { AnyView(Group { if !name.isEmpty { Text(name).font(.sectionName) } }) })
    }
}

extension Font {
    static let sectionName = Font.app(.subheadline, .semibold)
    /// Words, in the size of a system text style.
    static func app(_ style: Font.TextStyle, _ weight: Font.Weight? = nil) -> Font {
        .custom(Lettering.name(weight ?? (style == .headline ? .semibold : .regular)), size: Lettering.size(style), relativeTo: style)
    }
    /// Titles and numbers.
    static func display(_ style: Font.TextStyle, weight: Font.Weight = .bold) -> Font { .app(style, weight) }
    /// Where the size is set by what is around it, and doesn't grow.
    static func avenir(_ size: CGFloat, _ weight: Font.Weight) -> Font { .custom(Lettering.name(weight), fixedSize: size) }
}
