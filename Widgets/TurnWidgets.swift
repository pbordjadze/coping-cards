import AppIntents
import CardKit
import SwiftUI
import WidgetKit

/// A tap on the widget: the next card or step. It runs without opening the app.
struct TurnOver: AppIntent {
    static let title: LocalizedStringResource = "Next"
    static let isDiscoverable = false
    @Parameter(title: "Of") var key: String
    @Parameter(title: "How many") var count: Int
    @Parameter(title: "Starts over") var restarts: Bool
    init() {}
    init(_ key: String, of count: Int, restarts: Bool) { self.key = key; self.count = count; self.restarts = restarts }
    func perform() async throws -> some IntentResult {
        Turn.next(key, of: count, restarts: restarts)
        // every affirmations widget shows the same one
        if key == Affirmations.key { WidgetCenter.shared.reloadTimelines(ofKind: key) }
        return .result()
    }
}

// MARK: A set of cards

struct SetEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Pack"
    static let defaultQuery = SetQuery()
    let id: UUID
    let name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct SetQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [SetEntity] { all().filter { identifiers.contains($0.id) } }
    func suggestedEntities() async throws -> [SetEntity] { all() }
    private func all() -> [SetEntity] { CardSet.all().map { SetEntity(id: $0.id, name: $0.name) } }
}

struct ChooseSet: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Choose a pack"
    static let description = IntentDescription("Pick a pack, or leave it empty for all your cards.")
    @Parameter(title: "Pack (empty: all your cards)") var pack: SetEntity?
    @Parameter(title: "Show", default: .card) var face: Face
}

struct SetEntry: TimelineEntry {
    var date: Date
    var key = "all"
    var card: UUID?
    var name = ""
    var place = 0
    var count = 0
    var picture: UIImage?
}

struct SetProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> SetEntry { SetEntry(date: .now) }
    func snapshot(for choice: ChooseSet, in context: Context) async -> SetEntry { entry(choice, context.family) }
    func timeline(for choice: ChooseSet, in context: Context) async -> Timeline<SetEntry> { Timeline(entries: [entry(choice, context.family)], policy: .never) }

    private func entry(_ choice: ChooseSet, _ family: WidgetFamily) -> SetEntry {
        let shelf = Shelf.cards(), set = choice.pack.flatMap { p in CardSet.all().first { $0.id == p.id } }
        let cards = set.map { s in s.cards.compactMap { id in shelf.first { $0.id == id } } } ?? shelf
        guard !cards.isEmpty else { return SetEntry(date: .now) }
        let key = set?.id.uuidString ?? "all", place = Turn.at(key, restarts: false) % cards.count, card = cards[place]
        let picture = [choice.face.made, .card].lazy.compactMap { UIImage(contentsOfFile: Shelf.widget(card.id, $0, WidgetShape(family)).path) }.first
        return SetEntry(date: .now, key: key, card: card.id, name: card.title, place: place, count: cards.count, picture: picture)
    }
}

extension WidgetShape {
    init(_ family: WidgetFamily) {
        self = switch family {
        case .systemMedium: .medium
        case .systemLarge: .large
        default: .small
        }
    }
}

struct SetWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "set", intent: ChooseSet.self, provider: SetProvider()) { SetWidgetView(entry: $0) }
            .configurationDisplayName("Pack")
            .description("Tap for the next card in a pack.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
            .contentMarginsDisabled()
    }
}

struct SetWidgetView: View {
    var entry: SetEntry
    var body: some View {
        Group {
            if let picture = entry.picture {
                Button(intent: TurnOver(entry.key, of: entry.count, restarts: false)) {
                    Color.clear.overlay { Image(uiImage: picture).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFill() }
                        .clipped()
                        .contentShape(.rect)
                        .id(entry.card)
                        .transition(.push(from: .trailing))
                        .animation(.snappy(duration: 0.5), value: entry.card)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(entry.name), \(entry.place + 1) of \(entry.count)")
                .accessibilityHint("Shows the next card")
                .overlay(alignment: .bottom) { if (2...8).contains(entry.count) { Dots(at: entry.place, of: entry.count).padding(.bottom, 9).allowsHitTesting(false) } }
            } else {
                Label("Put cards in a pack to turn them here", systemImage: "rectangle.stack").font(.footnote).foregroundStyle(.secondary).padding()
            }
        }
        .containerBackground(.background, for: .widget)
    }
}

/// Which card this is, as small dots that show on any picture.
private struct Dots: View {
    var at: Int
    var of: Int
    var body: some View {
        HStack(spacing: 5) { ForEach(0..<of, id: \.self) { i in Circle().fill(.white.opacity(i == at ? 1 : 0.45)).frame(width: 5, height: 5) } }
            .padding(.horizontal, 7).padding(.vertical, 4)
            .background(.black.opacity(0.4), in: .capsule)
            .accessibilityHidden(true)
    }
}

// MARK: An exercise, a step at a time

enum Which: String, AppEnum {
    case box, senses
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Exercise"
    static let caseDisplayRepresentations: [Which: DisplayRepresentation] = [.box: "Box breathing", .senses: "Five senses"]
    var made: Exercise { switch self { case .box: .box; case .senses: .senses } }
}

/// What the exercise wears. Moonlight is the app's own tape, moon and stars.
enum StepWear: String, AppEnum {
    case plain, minarets, cut, ink, glow, poster, pencil, engraved
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Look"
    static let caseDisplayRepresentations: [StepWear: DisplayRepresentation] = [
        .plain: "Moonlight", .minarets: "Minarets", .cut: "Cut paper", .ink: "Brush and ink", .glow: "Glowing bay", .poster: "Mid-century", .pencil: "Colored pencil", .engraved: "Engraved",
    ]
    var look: PageLook? {
        switch self { case .plain: nil; case .minarets: .minarets; case .cut: .cut; case .ink: .ink; case .glow: .glow; case .poster: .poster; case .pencil: .pencil; case .engraved: .engraved }
    }
}

struct ChooseExercise: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Choose an exercise"
    static let description = IntentDescription("Tap the widget for each step.")
    @Parameter(title: "Exercise", default: .box) var exercise: Which
    @Parameter(title: "Look", default: .plain) var wear: StepWear
}

struct StepEntry: TimelineEntry {
    var date: Date
    var exercise = Exercise.box
    var place = 0
    /// What it wears, drawn already.
    var set: StepSet?
}

struct StepProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> StepEntry { StepEntry(date: .now) }
    func snapshot(for choice: ChooseExercise, in context: Context) async -> StepEntry { entry(choice.exercise.made, .now, await StepSet.made(choice.wear.look, choice.exercise.made, context.displaySize)) }
    func timeline(for choice: ChooseExercise, in context: Context) async -> Timeline<StepEntry> {
        let e = choice.exercise.made, now = Date.now, over = Turn.last(e.rawValue).addingTimeInterval(Turn.rest)
        let set = await StepSet.made(choice.wear.look, e, context.displaySize)
        return Timeline(entries: [entry(e, now, set)] + (over > now ? [entry(e, over, set)] : []), policy: .never)
    }
    private func entry(_ e: Exercise, _ date: Date, _ set: StepSet?) -> StepEntry { StepEntry(date: date, exercise: e, place: Turn.at(e.rawValue, restarts: true, date) % e.steps.count, set: set) }
}

struct StepWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "step", intent: ChooseExercise.self, provider: StepProvider()) { StepWidgetView(entry: $0) }
            .configurationDisplayName("Exercise")
            .description("Box breathing or the five senses, a step for each tap, in the look you choose.")
            .supportedFamilies([.systemSmall])
            .contentMarginsDisabled()
    }
}

struct StepWidgetView: View {
    @Environment(\.widgetContentMargins) private var margins
    var entry: StepEntry
    var body: some View {
        let step = entry.exercise.steps[entry.place]
        Button(intent: TurnOver(entry.exercise.rawValue, of: entry.exercise.steps.count, restarts: true)) {
            Group {
                // a look fills the widget to its edges
                if let set = entry.set { StepFace(exercise: entry.exercise, place: entry.place, set: set) } else {
                    Group { if entry.exercise == .box { box(step) } else { senses(step) } }.padding(margins)
                }
            }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .accessibilityLabel(entry.exercise == .box ? "\(step.words) for \(step.count)" : "\(step.count) \(step.words)")
        .accessibilityHint("Shows the next step")
        .containerBackground(for: .widget) { if let set = entry.set { Image(uiImage: set.paper).resizable() } else { Theme.paper } }
    }

    /// The moon goes along one side with each tap, as long as a widget may move for.
    private func box(_ step: Exercise.Step) -> some View {
        ZStack {
            BreathBox(tape: 13).padding(5)
            VStack(spacing: 0) {
                Text(step.words).font(.display(.headline)).minimumScaleFactor(0.7)
                Text("\(step.count)").font(.display(.largeTitle))
            }
            .multilineTextAlignment(.center)
            .padding(24)
            .id(entry.place)
            .transition(.opacity)
            GeometryReader { g in
                Moon(full: [0.25, 1, 0.6, 0.08][entry.place % 4], waning: entry.place >= 2).frame(width: 26, height: 26).position(BreathBox.corner(entry.place, in: g.size, inset: 5))
                    .animation(.easeInOut(duration: 2), value: entry.place)
            }
        }
    }

    private func senses(_ step: Exercise.Step) -> some View {
        VStack(spacing: 4) {
            Text("\(step.count)").font(.system(size: 58, weight: .bold, design: .serif)).foregroundStyle(Theme.accent).contentTransition(.numericText(countsDown: true))
            Text(step.words).font(.display(.subheadline, weight: .semibold)).multilineTextAlignment(.center).minimumScaleFactor(0.7).id(entry.place).transition(.push(from: .trailing))
            HStack(spacing: 4) { ForEach(0..<5, id: \.self) { i in Star(lit: i < step.count).frame(width: 14, height: 14) } }.padding(.top, 4)
        }
        .animation(.snappy(duration: 0.5), value: entry.place)
    }
}
