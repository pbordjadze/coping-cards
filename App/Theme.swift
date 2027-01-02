import SwiftUI
import UIKit

/// The look: iOS's own controls, Avenir for every word (`Lettering`), and a few colours, each measured from one lamplit corner
/// of house plants: its wall, its leaves, its lamp and its pots. Pictures lead and words stay few. The blue gem is for favorites.
enum Theme {
    /// Behind everything: the wall in the light, and the black mantel by night.
    static let paper = adaptive(0xEBE8E1, 0x0D0D10)
    /// Cards and grouped rows, on the paper: the white pots, and the grey one by night.
    static let surface = adaptive(0xF8F8F8, 0x292830)
    /// Links, icons and choices: a round leaf half in shade and, as that is too dark to read at night, one in full light then.
    static let accent = adaptive(0x4D6E1F, 0x91C156)
    /// Under the white words of the one main button on a screen, by day and by night.
    static let signature = adaptive(0x4D6E1F, 0x4D6E1F)
    /// The only colours of the moon and the stars: the lamp's rim.
    static let gold = adaptive(0xCCA567, 0xCCA567), goldLight = adaptive(0xF4CE8E, 0xF4CE8E)
    /// Around a star that says something, as gold alone is faint on day's paper: the lamp's straw in shade.
    static let goldEdge = adaptive(0x8E744F, 0xCCA567)
    /// The night behind them: the darkest leaves.
    static let deep = adaptive(0x2A3D0F, 0x2A3D0F)
    /// Lines drawn and not yet painted: the wall in shade, a little darker so it shows, and the lamp's dark band.
    static let outline = adaptive(0x827C74, 0x7E6855)
    static let quiet = Color.primary.opacity(0.7)
    static let corner: CGFloat = 20

    private static func adaptive(_ day: Int, _ night: Int) -> Color {
        func made(_ v: Int) -> UIColor { UIColor(red: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1) }
        return Color(UIColor { $0.userInterfaceStyle == .dark ? made(night) : made(day) })
    }
}

/// A gentle give under the finger.
struct Pressable: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var still
    func makeBody(configuration: Configuration) -> some View {
        let down = configuration.isPressed
        configuration.label
            .scaleEffect(down && !still ? 0.965 : 1).opacity(down && still ? 0.55 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: down)
    }
}

/// The frame every tile in the library shares: a square of surface with its picture on it, and its name below.
struct Tile<Picture: View>: View {
    var title: String
    var note = ""
    @ViewBuilder var picture: Picture

    var body: some View {
        let corner = Theme.corner
        VStack(alignment: .leading, spacing: 10) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { picture }
                .clipShape(.rect(cornerRadius: corner, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: corner, style: .continuous).strokeBorder(.primary.opacity(0.08), lineWidth: 0.5) }
                // the shadow of a plain shape: a clipped picture's own is drawn again at every frame that moves it
                .background { RoundedRectangle(cornerRadius: corner, style: .continuous).fill(Theme.surface).shadow(color: .black.opacity(0.08), radius: 14, y: 7) }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.display(.headline, weight: .semibold)).foregroundStyle(.primary).lineLimit(2)
                if !note.isEmpty { Text(note).font(.app(.subheadline)).foregroundStyle(Theme.quiet).lineLimit(1) }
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

/// The words on a button that shares the foot of the screen with another.
struct FootLabel: View {
    var words: String
    var wide: Bool
    init(_ words: String, wide: Bool = false) { self.words = words; self.wide = wide }
    var body: some View { Text(words).font(.app(.headline)).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, wide ? 8 : 0).padding(.vertical, 4) }
}

/// The words on a screen's one main button, which keeps one size and one place: the foot of the screen.
struct MainLabel: View {
    var words: String
    init(_ words: String) { self.words = words }
    var body: some View { Text(words).font(.app(.headline)).lineLimit(1).minimumScaleFactor(0.7).frame(minWidth: 200).padding(.vertical, 4) }
}

/// Where there is nothing to show, and why. The system's own, in the app's letters.
struct EmptyPlace: View {
    var title: String, icon: String, words: String
    init(_ title: String, _ icon: String, _ words: String = "") { self.title = title; self.icon = icon; self.words = words }
    var body: some View {
        ContentUnavailableView { Label { Text(title).font(.display(.title2)) } icon: { Image(systemName: icon) } } description: { if !words.isEmpty { Text(words).font(.app(.subheadline)) } }
    }
}

struct TabTitle: View {
    var words: String
    var body: some View { Text(words).font(.display(.largeTitle)).fixedSize().dynamicTypeSize(...DynamicTypeSize.large).accessibilityAddTraits(.isHeader) }
}

extension View {
    /// A tab's own title, drawn here: the system's large one has come back in its plain font now and then, and this can't.
    func tabTitle(_ words: String) -> some View {
        navigationTitle(words).toolbarTitleDisplayMode(.inline).toolbar {
            ToolbarItem(placement: .topBarLeading) { TabTitle(words: words) }.sharedBackgroundVisibility(.hidden)
            // or the system would say it again in the middle
            ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
        }
    }

    /// What stays at a screen's foot while the rest scrolls and fades away under it.
    func foot(@ViewBuilder _ inside: () -> some View) -> some View {
        safeAreaBar(edge: .bottom) { inside().frame(maxWidth: .infinity).padding(.vertical, 8) }.scrollEdgeEffectStyle(.soft, for: .bottom)
    }

    /// Two buttons beside each other at the foot: as large as their words can be and still be read whole.
    func twoUp() -> some View { padding(.horizontal, 16).dynamicTypeSize(...DynamicTypeSize.xxLarge) }

    /// One beside the main button.
    func sideButton() -> some View { buttonStyle(.glass).controlSize(.large) }

    func mainButton() -> some View { buttonStyle(.glassProminent).tint(Theme.signature).controlSize(.large) }
}
