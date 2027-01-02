import SwiftUI

/// Something to do in the moment, with the phone in hand.
enum Tool: Hashable, Identifiable {
    case box, senses, affirmations, sounds
    /// Led by words on the screen, with a toy or a painting that goes along.
    case guided(Meditation)

    static let plain: [Tool] = [.box, .senses, .affirmations, .sounds]
    static let meditations: [Tool] = Meditation.all.map(Tool.guided)

    var id: String { switch self { case .box: "box"; case .senses: "senses"; case .affirmations: "affirmations"; case .sounds: "sounds"; case .guided(let m): m.id } }
    /// The tool called this, and nothing for one that isn't in this app.
    static func named(_ id: String) -> Tool? { (plain + meditations).first { $0.id == id } }

    var title: String {
        switch self {
        case .box: Exercise.box.title
        case .senses: Exercise.senses.title
        case .affirmations: "Affirmations"
        case .sounds: "Sleep sounds"
        case .guided(let m): m.title
        }
    }
    var note: String {
        switch self {
        case .box: "Breathe in fours"
        case .senses: "Come back to right now"
        case .affirmations: "Something kind to read"
        case .sounds: "Noise, rain and waves"
        case .guided(let m): m.note
        }
    }
    /// It takes the whole screen, since every touch on its toy is play.
    var meditation: Meditation? { if case .guided(let m) = self { m } else { nil } }
}

/// A pack that comes with the app: pages and tools for one purpose, in one look. Nothing here is drawn.
struct Starter: Identifiable {
    /// The same at every launch.
    let id: UUID
    let name: String
    /// What it is for, in a few words.
    let note: String
    /// Templates: a tap on one makes a copy. Their ids are the ones Create's have in the same look.
    let pages: [Handout]
    let tools: [Tool]

    private init(_ n: UInt8, _ name: String, _ note: String, _ look: PageLook?, _ pages: [Template], _ tools: [String]) {
        id = UUID(uuid: (0x7E, 0x3A, 0x11, 0x5C, 0x20, 0x4B, 0x4D, 0x90, 0x8F, 0x62, 0, 0, 0, 0, 0, n))
        self.name = name
        self.note = note
        self.pages = pages.map { $0.page(in: look) }
        self.tools = tools.compactMap(Tool.named)
    }

    /// The numbers never change; a new pack takes the next one.
    static let all = [
        Starter(1, "Sleep", "Wind down, drift off", .glow, [.awake, .windDown, .sleepTips, .sleepWeek], ["sounds", "bay", "minarets", "box"]),
        Starter(2, "Grounding", "Back to right now", .ink, [.copingCard, .senses, .breathing, .gauge], ["senses", "box", "affirmations", "minarets", "jellyfish"]),
        Starter(3, "Worry", "Sort out a busy mind", .cut, [.control, .circles, .thoughts, .loop], ["box", "bay", "lake"]),
        Starter(4, "Feelings", "Notice and name them", .pencil, [.checkIn, .gauge, .both, .copingCard], ["affirmations", "senses"]),
        Starter(5, "Between sessions", "From week to week", .poster, [.session, .week, .checkIn], []),
        Starter(6, Template.pack, "Every page, plain", nil, Template.allCases, []),
    ]
}

/// A tool's tile. A tap opens it: a meditation over the whole screen, and anything else on the stack, where `opensTools` is set.
struct ToolTile: View {
    var tool: Tool
    var zoom: Namespace.ID
    @State private var playing = false

    var body: some View {
        if let m = tool.meditation {
            Button { playing = true } label: { tile }.buttonStyle(Pressable())
                .fullScreenCover(isPresented: $playing) { ToyScreen(meditation: m) }
        } else {
            NavigationLink(value: tool) { tile }.buttonStyle(Pressable()).matchedTransitionSource(id: tool, in: zoom)
        }
    }

    private var tile: some View { Tile(title: tool.title, note: tool.note) { ToolPicture(tool: tool) } }
}

extension View {
    /// Where a stack with tool tiles in it opens them.
    func opensTools(_ zoom: Namespace.ID) -> some View {
        navigationDestination(for: Tool.self) { t in
            ToolPage(tool: t).navigationTransition(.zoom(sourceID: t, in: zoom))
        }
    }
}

/// A tool on the stack. One that is also a widget says how to add it.
private struct ToolPage: View {
    var tool: Tool
    @State private var adding = false
    var body: some View {
        Group { switch tool { case .senses: SensesView(); case .affirmations: AffirmationsView(); case .sounds: SoundsView(); default: BreatheView() } }
            .navigationTitle(tool.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .tabBar)
            .toolbar {
                if tool == .affirmations || Exercise(rawValue: tool.id) != nil {
                    ToolbarItem(placement: .primaryAction) { Button("Widget") { adding = true }.accessibilityLabel("Add as a widget") }
                }
            }
            .sheet(isPresented: $adding) { StepsView(title: "Add the widget", steps: tool == .affirmations ? Array(StepsView.widget(tool.title, "").prefix(2)) : StepsView.widget("Exercise", "“\(tool.title)”"), note: tool == .affirmations ? "Each tap on it shows the next one." : "Each tap on it shows the next step.") }
    }
}

struct ToolPicture: View {
    var tool: Tool
    var body: some View {
        switch tool {
        case .box:
            BreathBox(tape: 15).padding(34)
                .overlay { GeometryReader { g in Moon(full: 1).frame(width: 30, height: 30).position(BreathBox.corner(1, in: g.size, inset: 34)) } }
        case .senses:
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                ForEach([5, 4, 3, 2, 1], id: \.self) { n in Text("\(n)").font(.system(size: 20 + CGFloat(n) * 6, weight: .bold, design: .serif)).foregroundStyle(Theme.accent) }
            }
        case .affirmations:
            AffirmationFace(words: "Small steps count.", look: .cut, art: 0.36, size: 19).background(PageLook.cut.ground.color)
        case .sounds:
            GeometryReader { g in LookArt(look: .glow, wide: g.size.width, about: 1.02) }.background(PageLook.glow.ground.color)
        case .guided(let m): Image(m.toy.id).resizable().scaledToFill()
        }
    }
}
