import SwiftUI

/// A diagram on a page, typed into where its words go.
struct DiagramView: View {
    @Binding var block: Block
    var dress: Dress
    /// How wide it is drawn, in points: a printed page has no screen to measure.
    var wide: CGFloat
    var editing = false

    var body: some View {
        let d = block.diagram ?? .venn, n = d.count(block.rows), tall = d.height(n) * wide
        ZStack(alignment: .topLeading) {
            Canvas { c, size in d.draw(c, size, n, dress.accent, on: dress.ground, look: dress.look, dyes: dress.dyes) }.accessibilityHidden(true)
            ForEach(Array(d.slots(n).enumerated()), id: \.offset) { i, slot in
                let box = CGSize(width: slot.box.width * wide, height: slot.box.height * wide), words = at(i).wrappedValue
                let size = Diagram.size(words.isEmpty ? slot.hint : words, in: box, base: dress.size * (slot.bold ? 1 : 0.9))
                Words(text: at(i), hint: slot.hint, editing: editing, side: slot.leading ? .leading : .center)
                    .font(dress.font(size / dress.size, slot.bold ? .semibold : .regular))
                    .multilineTextAlignment(slot.leading ? .leading : .center)
                    .frame(width: box.width, height: box.height, alignment: slot.leading ? (slot.bold || d == .gauge ? .leading : .topLeading) : .center)
                    .offset(x: slot.box.minX * wide, y: slot.box.minY * wide)
            }
        }
        .frame(width: wide, height: tall, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(d.rawValue)
    }

    private func at(_ i: Int) -> Binding<String> {
        Binding { i < block.items.count ? block.items[i] : "" } set: { new in
            while block.items.count <= i { block.items.append("") }
            block.items[i] = new
        }
    }
}

/// A diagram small, to choose by.
struct DiagramTile: View {
    var diagram: Diagram
    /// The look of the page it would begin.
    var look: PageLook?
    var body: some View {
        let paper = look?.ground.color ?? .white
        let n = diagram.start, tall = diagram.height(n)
        Tile(title: diagram.rawValue) {
            Canvas { c, size in diagram.draw(c, size, n, look?.accent.color ?? Craft.leaf, on: paper, look: look, dyes: look?.dyes()) }.aspectRatio(1 / tall, contentMode: .fit).padding(16)
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(paper)
        }
        .frame(width: 132)
    }
}
