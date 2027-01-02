import CardKit
import SwiftUI

/// The looks in a row, to choose one: the app's own first, and then whatever else is offered.
struct LookRow<More: View>: View {
    @Binding var look: PageLook?
    /// Something else is chosen, so none of these is.
    var elsewhere = false
    @ViewBuilder var more: More

    var body: some View {
        ScrollViewReader { row in
            ScrollView(.horizontal, showsIndicators: false) { tiles }
                // the chosen one is in sight from the start
                .onAppear { if let look, !elsewhere { row.scrollTo(look, anchor: .center) } }
        }
    }

    private var tiles: some View {
        HStack(alignment: .top, spacing: 12) {
            LookTile(name: "Moonlight", on: look == nil && !elsewhere, tap: { look = nil }) {
                Color.white.overlay { VStack(alignment: .leading, spacing: 7) { Tape(.moonlight, seed: 3).frame(width: 44, height: 12).rotationEffect(.degrees(-3)); ForEach(0..<3, id: \.self) { _ in Capsule().fill(.black.opacity(0.15)).frame(width: 64, height: 3) } } }
            }
            ForEach(PageLook.allCases) { l in
                LookTile(name: l.rawValue, on: look == l && !elsewhere, tap: { look = l }) {
                    // its art, its lettering and its line: what tells it from the others
                    l.ground.color
                        .overlay(alignment: .top) { LookArt(look: l, wide: 150, about: 0.24) }
                        .overlay(alignment: .bottom) {
                            Text("Aa").font(Faces.font(l.titleFace, 24, l.titleWeight)).foregroundStyle(l.accent.color).fixedSize()
                                .frame(width: 84, height: 30, alignment: l.centered ? .center : .leading)
                                .overlay(alignment: .bottom) { Inked { z in l.rule(z.width, 12, 0, l.dyes()) }.frame(height: 1) }
                                .padding(.bottom, 7)
                        }
                }
                .id(l)
            }
            more
        }
        .padding(.vertical, 4)
    }
}

struct LookTile<Picture: View>: View {
    var name: String
    var on: Bool
    var tap: () -> Void
    @ViewBuilder var picture: Picture
    var body: some View {
        Button(action: tap) {
            VStack(spacing: 6) {
                picture.frame(width: 104, height: 74).clipShape(.rect(cornerRadius: 12))
                    .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.1), lineWidth: 0.5) }
                    .padding(3).overlay { if on { RoundedRectangle(cornerRadius: 15).strokeBorder(.tint, lineWidth: 2.5) } }
                Text(name).font(.app(.caption, on ? .semibold : .regular)).foregroundStyle(Color.primary).lineLimit(2).multilineTextAlignment(.center).dynamicTypeSize(...DynamicTypeSize.xxxLarge).frame(width: 110)
            }
        }
        .buttonStyle(Pressable())
        .accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
    }
}

extension Handout {
    /// Its look, unless it is from a newer app than this.
    var style: PageLook? { look.flatMap(PageLook.init) }

    /// The same words in another look. What was chosen for single pieces stays.
    func wearing(_ l: PageLook?) -> Handout {
        var h = self
        h.look = l?.rawValue
        h.letters = .serif
        h.face = l?.face ?? Handout().face
        h.titleFace = l?.titleFace
        h.centered = l.map(\.centered)
        h.color = nil
        h.dress = nil
        h.tape = l == nil ? .moonlight : nil
        return h
    }
}
