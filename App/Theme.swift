import SwiftUI
import UIKit

/// The look, which is Paint by Moonlight's: iOS's own controls on cool paper by day and on night, New York for titles and
/// numbers, plum for what matters, gold for moons and stars. Pictures lead and words stay few. The blue gem is for favorites.
enum Theme {
    /// Behind everything.
    static let paper = adaptive(0xF2F1F4, 0x141117)
    /// Cards and grouped rows, on the paper.
    static let surface = adaptive(0xFFFFFF, 0x1F1B23)
    /// Links, icons and choices: plum by day and, as plum is too dark to read at night, gold then.
    static let accent = adaptive(0x7B3F7E, 0xC9A24A)
    /// Under the white words of the one main button on a screen, by day and by night.
    static let signature = adaptive(0x7B3F7E, 0x7B3F7E)
    /// The only colours of the moon and the stars.
    static let gold = adaptive(0xC9A24A, 0xC9A24A), goldLight = adaptive(0xEDD089, 0xEDD089)
    /// Around a star that says something: gold alone is faint on day's paper.
    static let goldEdge = adaptive(0x8C6B22, 0xC9A24A)
    /// The sky behind them.
    static let midnight = adaptive(0x2F3F70, 0x2F3F70)
    /// Lines drawn and not yet painted.
    static let outline = adaptive(0x8E8693, 0x6E6874)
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
    @Environment(\.pageLook) private var look
    func makeBody(configuration: Configuration) -> some View {
        let down = configuration.isPressed, give = down && !still ? Give(look) : Give()
        configuration.label
            .scaleEffect(give.scale).rotationEffect(.degrees(give.turn)).offset(x: give.along, y: give.drop)
            .brightness(down && look == .glow ? 0.14 : 0)
            .opacity(down && (still || look == .ink) ? 0.55 : 1)
            .animation(look == .poster ? .linear(duration: 0.07) : .spring(response: 0.3, dampingFraction: look == .pencil || look == .minarets ? 0.35 : 0.7), value: down)
    }
}

/// How a thing moves while it is pressed. Each look has its own way: cut paper lifts, a pencil page is jogged, a printed
/// block is knocked along, a plate is pressed in, water swells, towers rock, and ink only soaks in.
private struct Give {
    var scale: CGFloat = 1, turn = 0.0, along: CGFloat = 0, drop: CGFloat = 0
    init() {}
    init(_ look: PageLook?) {
        switch look {
        case nil: scale = 0.965
        case .cut: turn = 1.6; drop = -3
        case .ink: break
        // both towers rock
        case .minarets: turn = 1.2
        case .glow: scale = 1.02
        case .poster: along = 4; drop = 4
        case .pencil: turn = -1.4
        case .engraved: scale = 0.95
        }
    }
}

/// The frame every tile in the library shares: a square of surface with its picture on it, and its name below.
struct Tile<Picture: View>: View {
    var title: String
    var note = ""
    @ViewBuilder var picture: Picture
    @Environment(\.pageLook) private var look

    var body: some View {
        let corner = look?.corner ?? Theme.corner
        VStack(alignment: .leading, spacing: 10) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { picture }
                .clipShape(.rect(cornerRadius: corner, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: corner, style: .continuous).strokeBorder(.primary.opacity(look == nil ? 0.08 : 0.3), lineWidth: look == .poster ? 2 : look == nil ? 0.5 : 1) }
                // the shadow of a plain shape: a clipped picture's own is drawn again at every frame that moves it
                .background { RoundedRectangle(cornerRadius: corner, style: .continuous).fill(Theme.surface).shadow(color: .black.opacity(0.08), radius: 14, y: 7) }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(look?.lettering(17, .headline, .semibold) ?? .display(.headline, weight: .semibold)).foregroundStyle(look?.words.color ?? .primary).lineLimit(2)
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
    @Environment(\.pageLook) private var look
    var body: some View { Text(text).font(look?.lettering(23, .title2, .semibold) ?? .display(.title2)).foregroundStyle(look?.accent.color ?? .primary).accessibilityAddTraits(.isHeader) }
}

/// The words on a button that shares the foot of the screen with another.
struct FootLabel: View {
    var words: String
    var wide: Bool
    init(_ words: String, wide: Bool = false) { self.words = words; self.wide = wide }
    var body: some View { Text(words).font(.headline).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, wide ? 8 : 0).padding(.vertical, 4) }
}

/// The words on a screen's one main button, which keeps one size and one place: the foot of the screen.
struct MainLabel: View {
    var words: String
    init(_ words: String) { self.words = words }
    var body: some View { Text(words).font(.headline).lineLimit(1).minimumScaleFactor(0.7).frame(minWidth: 200).padding(.vertical, 4) }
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
