import SwiftUI

/// Something to do in the moment, with the phone in hand.
enum Tool: String, CaseIterable, Identifiable {
    case box, senses, sounds, bay, minarets
    var id: String { rawValue }

    var title: String {
        switch self {
        case .box: Exercise.box.title
        case .senses: Exercise.senses.title
        case .sounds: "Sleep sounds"
        case .bay: "Mosquito Bay"
        case .minarets: "The Shaking Minarets"
        }
    }
    var note: String {
        switch self {
        case .box: "Breathe in fours"
        case .senses: "Come back to right now"
        case .sounds: "White noise, rain, waves"
        case .bay: "Stir the water and it glows"
        case .minarets: "Rock one, the other answers"
        }
    }
    /// A whole toy from Terra Forma. It takes the whole screen, since every touch on it is play.
    var toy: Toy? { switch self { case .bay: .bay; case .minarets: .minarets; default: nil } }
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

    private init(_ n: UInt8, _ name: String, _ note: String, _ look: PageLook?, _ pages: [Template], _ tools: [Tool]) {
        id = UUID(uuid: (0x7E, 0x3A, 0x11, 0x5C, 0x20, 0x4B, 0x4D, 0x90, 0x8F, 0x62, 0, 0, 0, 0, 0, n))
        self.name = name
        self.note = note
        self.pages = pages.map { $0.page(in: look) }
        self.tools = tools
    }

    /// The numbers never change; a new pack takes the next one.
    static let all = [
        Starter(1, "Sleep", "For winding down, and for nights awake", .glow, [.awake, .windDown, .sleepTips, .sleepWeek], [.sounds, .bay, .minarets, .box]),
        Starter(2, "Grounding", "For coming back to right now", .ink, [.copingCard, .senses, .breathing, .gauge], [.senses, .box]),
        Starter(3, "Worry", "For sorting out what's on your mind", .cut, [.control, .circles, .thoughts, .loop], [.box]),
        Starter(4, "Feelings", "For noticing and naming them", .pencil, [.checkIn, .gauge, .both, .copingCard], [.senses]),
        Starter(5, "Between sessions", "For keeping track from week to week", .poster, [.session, .week, .checkIn], []),
        Starter(6, Template.pack, "Every page, plain, to make your own", nil, Template.allCases, []),
    ]
}

/// A tool's tile. A tap opens it: a toy over the whole screen, and anything else on the stack, where `opensTools` is set.
struct ToolTile: View {
    var tool: Tool
    var zoom: Namespace.ID
    @State private var playing = false

    var body: some View {
        if tool.toy != nil {
            Button { playing = true } label: { tile }.buttonStyle(Pressable())
                .fullScreenCover(isPresented: $playing) { if let t = tool.toy { ToyScreen(toy: t) } }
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
        Group { switch tool { case .senses: SensesView(); case .sounds: SoundsView(); default: BreatheView() } }
            .navigationTitle(tool.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .tabBar)
            .toolbar {
                if Exercise(rawValue: tool.rawValue) != nil {
                    ToolbarItem(placement: .primaryAction) { Button("Add as a widget", systemImage: "square.grid.2x2") { adding = true } }
                }
            }
            .sheet(isPresented: $adding) { StepsView(title: "Add the widget", steps: StepsView.widget("Exercise", "“\(tool.title)”"), note: "Each tap on it shows the next step.") }
    }
}

struct ToolPicture: View {
    var tool: Tool
    var body: some View {
        switch tool {
        case .box:
            BreathBox(tape: 15).padding(34)
                .overlay { GeometryReader { g in Gem().frame(width: 28, height: 28).position(BreathBox.corner(1, in: g.size, inset: 34)) } }
        case .senses:
            HStack(alignment: .firstTextBaseline, spacing: 7) {
                ForEach([5, 4, 3, 2, 1], id: \.self) { n in Text("\(n)").font(.system(size: 20 + CGFloat(n) * 6, weight: .bold, design: .serif)).foregroundStyle(Theme.accent) }
            }
        case .sounds:
            GeometryReader { g in LookArt(look: .glow, wide: g.size.width, about: 1.02) }.background(PageLook.glow.ground.color)
        case .bay: Image(.bay).resizable().scaledToFill()
        case .minarets: Image(.minarets).resizable().scaledToFill()
        }
    }
}
