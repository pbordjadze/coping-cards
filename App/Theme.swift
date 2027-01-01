import SwiftUI
import UIKit

/// The look: iOS's own controls on warm paper, New York for titles, one strong colour (the blue of the first cards' tape and gems). Pictures lead and words stay few.
enum Theme {
    /// Behind everything.
    static let paper = adaptive(0xF7F4EE, 0x17151B)
    /// Cards and grouped rows, on the paper.
    static let surface = adaptive(0xFFFFFF, 0x242129)
    /// Links, icons and choices.
    static let accent = adaptive(0x1F479F, 0x9DB9FF)
    /// Under the white words of the one main button on a screen, by day and by night.
    static let signature = adaptive(0x1F479F, 0x3560C4)
    static let quiet = Color.primary.opacity(0.7)
    static let corner: CGFloat = 20

    private static func adaptive(_ day: Int, _ night: Int) -> Color {
        func made(_ v: Int) -> UIColor { UIColor(red: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1) }
        return Color(UIColor { $0.userInterfaceStyle == .dark ? made(night) : made(day) })
    }

    static func styleTitles() {
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: serif(.largeTitle, 34, .bold)]
        bar.titleTextAttributes = [.font: serif(.headline, 17, .semibold)]
    }

    private static func serif(_ style: UIFont.TextStyle, _ size: CGFloat, _ weight: UIFont.Weight) -> UIFont {
        let plain = UIFont.systemFont(ofSize: size, weight: weight)
        return UIFontMetrics(forTextStyle: style).scaledFont(for: plain.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: size) } ?? plain)
    }
}

extension Font {
    /// New York, for titles.
    static func display(_ style: Font.TextStyle, weight: Font.Weight = .bold) -> Font { .system(style, design: .serif, weight: weight) }
}

/// A gentle give under the finger.
struct Pressable: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var still
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !still ? 0.965 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// The frame every tile in the library shares: a square of surface with its picture on it, and its name below.
struct Tile<Picture: View>: View {
    var title: String
    var note = ""
    @ViewBuilder var picture: Picture

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { picture }
                .clipShape(.rect(cornerRadius: Theme.corner, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: Theme.corner, style: .continuous).strokeBorder(.primary.opacity(0.08), lineWidth: 0.5) }
                // the shadow of a plain shape: a clipped picture's own is drawn again at every frame that moves it
                .background { RoundedRectangle(cornerRadius: Theme.corner, style: .continuous).fill(Theme.surface).shadow(color: .black.opacity(0.08), radius: 14, y: 7) }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.display(.headline, weight: .semibold)).lineLimit(2)
                if !note.isEmpty { Text(note).font(.subheadline).foregroundStyle(Theme.quiet).lineLimit(1) }
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 4)
        }
        .contentShape(.rect)
        .contentShape(.contextMenuPreview, .rect(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(note.isEmpty ? title : "\(title), \(note)")
        .accessibilityAddTraits(.isButton)
    }
}

/// A heading over a grid.
struct GridHeading: View {
    var text: String
    var body: some View { Text(text).font(.display(.title2)).accessibilityAddTraits(.isHeader) }
}

/// The words on a screen's one main button, which keeps one size and one place: the foot of the screen.
struct MainLabel: View {
    var words: String
    init(_ words: String) { self.words = words }
    var body: some View { Text(words).font(.headline).lineLimit(1).minimumScaleFactor(0.7).frame(minWidth: 200).padding(.vertical, 4) }
}

extension View {
    /// What stays at a screen's foot while the rest scrolls and fades away under it.
    func foot(@ViewBuilder _ inside: () -> some View) -> some View {
        safeAreaBar(edge: .bottom) { inside().frame(maxWidth: .infinity).padding(.vertical, 8) }.scrollEdgeEffectStyle(.soft, for: .bottom)
    }

    /// Two buttons beside each other at the foot: as large as their words can be and still be read whole.
    func twoUp() -> some View { padding(.horizontal, 16).dynamicTypeSize(...DynamicTypeSize.xxLarge) }

    func mainButton() -> some View { buttonStyle(.glassProminent).tint(Theme.signature).controlSize(.large) }
}
