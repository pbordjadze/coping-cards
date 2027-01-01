import AppIntents
import CardKit
import SwiftUI
import WidgetKit

// MARK: What can be chosen by holding the widget, then Edit Widget

struct CardEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Card"
    static let defaultQuery = CardQuery()
    let id: UUID
    let name: String
    var typed = false
    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: typed ? "Typed" : "Scanned", image: .init(url: Shelf.widget(id, .card, .small)))
    }
}

struct CardQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [CardEntity] { all().filter { identifiers.contains($0.id) } }
    func suggestedEntities() async throws -> [CardEntity] { all() }
    private func all() -> [CardEntity] { Shelf.cards().map { CardEntity(id: $0.id, name: $0.title, typed: $0.typed == true) } }
}

enum Face: String, AppEnum {
    case card, words, sticker, pattern
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Style"
    static let caseDisplayRepresentations: [Face: DisplayRepresentation] = [
        .card: "The whole card", .words: "Its words", .sticker: "Its pictures", .pattern: "Its pattern",
    ]
    var made: WidgetFace { WidgetFace(rawValue: rawValue) ?? .card }
}

struct ChooseCard: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Choose a card"
    static let description = IntentDescription("Pick a card, or leave it empty for a different one each day.")
    @Parameter(title: "Card (empty: a new one each day)") var card: CardEntity?
    @Parameter(title: "Show", default: .card) var face: Face
}

// MARK: The widgets

struct CardEntry: TimelineEntry {
    var date: Date
    var id: UUID?
    var name = ""
    var picture: UIImage?
}

struct CardProvider: AppIntentTimelineProvider {
    var lock = false

    func placeholder(in context: Context) -> CardEntry { CardEntry(date: .now) }

    func snapshot(for choice: ChooseCard, in context: Context) async -> CardEntry { entry(choice, context.family, .now) }

    func timeline(for choice: ChooseCard, in context: Context) async -> Timeline<CardEntry> {
        let now = Date.now
        var entries = [entry(choice, context.family, now)]
        if choice.card == nil, let midnight = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now)) {
            entries.append(entry(choice, context.family, midnight))
        }
        // the app reloads it when a card changes; this only turns the page at midnight
        return Timeline(entries: entries, policy: choice.card == nil ? .atEnd : .never)
    }

    private func entry(_ choice: ChooseCard, _ family: WidgetFamily, _ date: Date) -> CardEntry {
        let cards = Shelf.cards()
        guard let card = cards.first(where: { $0.id == choice.card?.id }) ?? Shelf.today(cards, date) else { return CardEntry(date: date) }
        if lock { return CardEntry(date: date, id: card.id, name: card.title, picture: UIImage(contentsOfFile: Shelf.lockWidget(card.id).path)) }
        let shape = WidgetShape(family)
        // not every card has every face: a painted one has no words to lift
        let picture = [choice.face.made, .card].lazy.compactMap { UIImage(contentsOfFile: Shelf.widget(card.id, $0, shape).path) }.first
        return CardEntry(date: date, id: card.id, name: card.title, picture: picture)
    }
}

private func link(_ id: UUID?) -> URL? { id.flatMap { URL(string: "copingcards://card/\($0.uuidString)") } }

struct CardWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "card", intent: ChooseCard.self, provider: CardProvider()) { entry in
            CardWidgetView(entry: entry)
        }
        .configurationDisplayName("Card")
        .description("Any card in your library, scanned or typed, or a different one each day.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
        .contentMarginsDisabled()
    }
}

struct CardWidgetView: View {
    var entry: CardEntry
    var body: some View {
        Group {
            if let picture = entry.picture {
                Color.clear.overlay {
                    Image(uiImage: picture).resizable().widgetAccentedRenderingMode(.fullColor).scaledToFill()
                }
                .clipped()
                .accessibilityLabel(entry.name)
            } else {
                Label("Make a card to see it here", systemImage: "rectangle.dashed").font(.footnote).foregroundStyle(.secondary).padding()
            }
        }
        .containerBackground(.background, for: .widget)
        .widgetURL(link(entry.id))
    }
}

struct LockCardWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "lock-card", intent: ChooseCard.self, provider: CardProvider(lock: true)) { entry in
            LockCardView(entry: entry)
        }
        .configurationDisplayName("Card")
        .description("A card and its name, under the clock.")
        .supportedFamilies([.accessoryRectangular])
    }
}

struct LockCardView: View {
    var entry: CardEntry
    var body: some View {
        Group {
            if let picture = entry.picture {
                HStack(spacing: 8) {
                    Image(uiImage: picture).resizable().renderingMode(.template).scaledToFit()
                    if !entry.name.isEmpty { Text(entry.name).font(.system(.headline, design: .serif)).minimumScaleFactor(0.7).lineLimit(3) }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(entry.name.isEmpty ? "A card" : entry.name)
            } else {
                Text(entry.name.isEmpty ? "Coping Cards" : entry.name).font(.headline).minimumScaleFactor(0.6)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .containerBackground(.clear, for: .widget)
        .widgetURL(link(entry.id))
    }
}
