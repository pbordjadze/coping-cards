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
