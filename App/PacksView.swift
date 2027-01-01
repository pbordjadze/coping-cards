import SwiftUI

/// Handouts under the type of material each one is.
struct ByMaterial<Item: View>: View {
    var handouts: [Handout]
    @ViewBuilder var item: (Handout) -> Item

    var body: some View {
        ForEach(Genre.allCases) { m in
            let some = handouts.filter { $0.sort == m }
            if !some.isEmpty {
                VStack(alignment: .leading, spacing: 16) {
                    GridHeading(text: m.rawValue)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 18, alignment: .top)], spacing: 26) {
                        ForEach(some) { item($0) }
                    }
                }
            }
        }
    }
}

extension Library {
    func cards(in pages: [Client.Page]) -> [SavedCard] {
        pages.compactMap { p -> SavedCard? in
            self[p.id]
        }
    }

    /// The things named, for a fan of them.
    func sheets(_ pages: [Client.Page]) -> [Fan.Sheet] {
        pages.compactMap { p -> Fan.Sheet? in
            self[p.id].map(Fan.Sheet.card) ?? handout(p.id).map(Fan.Sheet.handout)
        }
    }
}

/// The first few things in a set, fanned and taped together.
struct Fan: View {
    enum Sheet: Identifiable {
        case card(SavedCard), handout(Handout)
        var id: UUID { switch self { case .card(let c): c.id; case .handout(let h): h.id } }
    }
    var sheets: [Sheet]
    var scale: CGFloat = 1

    var body: some View {
        let some = Array(sheets.prefix(3).enumerated()), wide = 66 * scale, high = 60 * scale
        ZStack {
            ForEach(some.reversed(), id: \.element.id) { i, s in
                Group { switch s { case .card(let c): CardPicture(card: c, side: .front); case .handout(let h): HandoutPicture(handout: h) } }
                    .frame(width: wide, height: high)
                    .rotationEffect(.degrees([-3, 6, -9][i]))
                    .offset(x: [0, 7, -7][i] * scale, y: [4, 1, 1][i] * scale)
            }
            if let first = sheets.first { Tape(for: first.id).frame(width: 32 * scale, height: 10 * scale).rotationEffect(.degrees(-4)).offset(y: 5 * scale - tall(first) / 2) }
        }
        .accessibilityHidden(true)
    }

    /// How tall the top one is in its 66 by 60, so the tape holds its edge.
    private func tall(_ s: Sheet) -> CGFloat {
        guard case .card(let c) = s, c.front.upright == (c.front.turn % 2 == 1) else { return 60 * scale }
        return min(60, 66 / c.front.size.ratio) * scale
    }
}

/// Where the first things in a set will lie.
struct EmptySheets: View {
    var body: some View {
        ZStack {
            ForEach([6.0, -3.0], id: \.self) { turn in
                RoundedRectangle(cornerRadius: 6).fill(Theme.surface)
                    .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(.primary.opacity(0.22), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])) }
                    .frame(width: 84, height: 108).rotationEffect(.degrees(turn)).offset(x: turn)
            }
        }
        .accessibilityHidden(true)
    }
}

/// A pack that comes with the app: its tools, then its pages, to read or to make one's own.
struct StarterView: View {
    let id: UUID
    var zoom: Namespace.ID
    @State private var reading: Reader.Open?
    @State private var sending = false

    var body: some View {
        if let s = Starter.all.first(where: { $0.id == id }) {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    Text(s.note).foregroundStyle(Theme.quiet)
                    if !s.tools.isEmpty { part("Tools") { ForEach(s.tools) { ToolTile(tool: $0, zoom: zoom) } } }
                    part("Cards and handouts") {
                        ForEach(s.pages) { h in
                            NavigationLink(value: Spot.sample(h.id)) { HandoutTile(handout: h, note: h.isCard ? "Card" : "Handout").favored(.handout(h.id)) }
                                .buttonStyle(Pressable())
                                .matchedTransitionSource(id: Spot.sample(h.id), in: zoom)
                                .contextMenu { FavoriteButton(page: .handout(h.id)) }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 40)
            }
            .background(Theme.paper)
            .foot { SetButtons { reading = Reader.Open(leaves: s.pages.map(Reader.Leaf.handout)) } send: { sending = true } }
            .sheet(isPresented: $sending) {
                let pages = s.pages.map { Client.Page.handout($0.id) }
                SendView(pages: pages, name: s.name, pack: Pack(name: s.name, by: "Ready-made", pages: pages), tools: !s.tools.isEmpty)
            }
            #if DEBUG
            .onAppear { if UserDefaults.standard.string(forKey: "show") == "startersend" { sending = true } }
            #endif
            .fullScreenCover(item: $reading) { Reader($0) }
            .navigationTitle(s.name)
            .navigationBarTitleDisplayMode(.large)
            .toolbar(.hidden, for: .tabBar)
        }
    }

    private func part(_ title: String, @ViewBuilder _ tiles: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            GridHeading(text: title)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 18, alignment: .top)], spacing: 26) { tiles() }
        }
    }
}

/// A page of a ready-made pack, to read. Making it one's own puts a copy in the library, in this one's place.
struct SampleView: View {
    @Environment(Library.self) private var library
    let id: UUID
    var open: (Spot) -> Void
    @State private var reading: Reader.Open?
    @State private var sending = false

    var body: some View {
        if let h = Template.find(id) {
            HandoutSheet(handout: h)
                .contentShape(.rect)
                .onTapGesture { reading = Reader.Open(leaves: [.handout(h)]) }
                .accessibilityAction(named: "Full screen") { reading = Reader.Open(leaves: [.handout(h)]) }
                .fullScreenCover(item: $reading) { Reader($0) }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.paper)
                .foot {
                    HStack(spacing: 12) {
                        Button { sending = true } label: { FootLabel("Send or print") }.sideButton()
                        Button { let mine = h.copied(); library.keep(mine); open(.page(.handout(mine.id))) } label: { FootLabel("Add to my library") }.mainButton()
                    }
                    .twoUp()
                }
                .sheet(isPresented: $sending) { SendView(pages: [.handout(id)], name: h.name) }
                .navigationTitle(h.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar(.hidden, for: .tabBar)
                .toolbar { ToolbarItem(placement: .primaryAction) { FavoriteToggle(page: .handout(id)) } }
        }
    }
}
