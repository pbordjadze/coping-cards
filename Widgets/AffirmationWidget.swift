import AppIntents
import SwiftUI
import WidgetKit

/// What the widget wears: the same as in the app, until it is given its own.
enum Wear: String, AppEnum {
    case app, plain, cut, ink, glow, poster, pencil, engraved, minarets
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Look"
    static let caseDisplayRepresentations: [Wear: DisplayRepresentation] = [
        .app: "Same as in the app", .plain: "Moonlight", .cut: "Cut paper", .ink: "Brush and ink", .glow: "Glowing bay", .poster: "Mid-century", .pencil: "Colored pencil", .engraved: "Engraved", .minarets: "Minarets",
    ]
    func look(_ app: PageLook?) -> PageLook? {
        switch self { case .app: app; case .plain: nil; case .cut: .cut; case .ink: .ink; case .glow: .glow; case .poster: .poster; case .pencil: .pencil; case .engraved: .engraved; case .minarets: .minarets }
    }
}

struct ChooseWear: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Choose a look"
    static let description = IntentDescription("Write your own affirmations in the app, under Tools.")
    @Parameter(title: "Look", default: .app) var wear: Wear
}

struct AffirmationEntry: TimelineEntry {
    var date: Date
    var words: String?
    var place = 0
    var count = 0
    var look: PageLook?
    var picture: UIImage?
}

struct AffirmationProvider: AppIntentTimelineProvider {
    /// How tall the art is on each size.
    static func art(_ f: WidgetFamily, _ words: String?) -> CGFloat { f == .systemMedium ? 0.16 : (words?.count ?? 0) > 60 && f == .systemSmall ? 0.2 : 0.34 }

    func placeholder(in context: Context) -> AffirmationEntry { AffirmationEntry(date: .now, words: Affirmations.ready[0], count: 1) }
    func snapshot(for choice: ChooseWear, in context: Context) async -> AffirmationEntry { await entry(choice, context) }
    func timeline(for choice: ChooseWear, in context: Context) async -> Timeline<AffirmationEntry> { Timeline(entries: [await entry(choice, context)], policy: .never) }

    private func entry(_ choice: ChooseWear, _ context: Context) async -> AffirmationEntry {
        let family = context.family, wide = context.displaySize.width, wear = choice.wear
        return await Self.entry(Affirmations.read(), wear, family, wide)
    }

    @MainActor static func entry(_ a: Affirmations, _ wear: Wear, _ family: WidgetFamily, _ wide: CGFloat) -> AffirmationEntry {
        let look = wear.look(a.look.flatMap(PageLook.init)), now = a.now()
        // one picture, and not thousands of strokes, for the widget to keep
        let picture = look.flatMap { l -> UIImage? in let r = ImageRenderer(content: LookArt(look: l, wide: wide, about: art(family, now?.words))); r.scale = 3; return r.uiImage }
        return AffirmationEntry(date: .now, words: now?.words, place: now?.place ?? 0, count: a.words.count, look: look, picture: picture)
    }
}

struct AffirmationWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: Affirmations.key, intent: ChooseWear.self, provider: AffirmationProvider()) { AffirmationWidgetView(entry: $0) }
            .configurationDisplayName("Affirmations")
            .description("Tap for the next one. Write your own in the app, under Tools.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
            .contentMarginsDisabled()
    }
}

struct AffirmationWidgetView: View {
    @Environment(\.widgetFamily) private var family
    var entry: AffirmationEntry
    /// For pictures of it outside a widget.
    var of: WidgetFamily?

    var body: some View {
        let f = of ?? family
        Group {
            if let words = entry.words {
                Button(intent: TurnOver(Affirmations.key, of: entry.count, restarts: false)) {
                    AffirmationFace(words: words, look: entry.look, art: AffirmationProvider.art(f, words), picture: entry.picture, size: f == .systemLarge ? 32 : f == .systemMedium ? 22 : 18)
                        .contentShape(.rect)
                        .animation(.snappy(duration: 0.5), value: entry.place)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(words)
                .accessibilityHint("Shows the next one")
            } else {
                Text("Write one, or turn some on, in the app under Tools.").font(.app(.footnote)).foregroundStyle(entry.look?.words.color ?? .secondary).multilineTextAlignment(.center).padding()
            }
        }
        .containerBackground(entry.look?.ground.color ?? Theme.surface, for: .widget)
    }
}
