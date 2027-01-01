import CardKit
import SwiftUI
import WidgetKit

/// An exercise's look as pictures, drawn once: a widget keeps three, and not thousands of strokes.
struct StepSet {
    var look: PageLook
    /// Behind everything; then the box, or the art across the top; then what goes around, and counts.
    var paper: UIImage, art: UIImage, marker: UIImage

    /// How tall the art is over the senses, in widths.
    static let top: CGFloat = 0.26

    @MainActor static func made(_ look: PageLook?, _ e: Exercise, _ size: CGSize) -> StepSet? {
        guard let look, size.width > 1, size.height > 1 else { return nil }
        func picture(_ view: some View) -> UIImage? { let r = ImageRenderer(content: view); r.scale = 3; return r.uiImage }
        func strokes(_ size: CGSize, _ all: [Stroke]) -> some View { Canvas { c, _ in c.paint(all) }.frame(width: size.width, height: size.height) }
        let art = e == .box ? picture(strokes(size, look.breath(size))) : picture(LookArt(look: look, wide: size.width, about: top))
        guard let paper = picture(strokes(size, look.grain(size)).background(look.ground.color)), let art, let marker = picture(strokes(CGSize(width: 30, height: 30), look.marker(30))) else { return nil }
        return StepSet(look: look, paper: paper, art: art, marker: marker)
    }
}

/// One step of an exercise in its look, filling whatever it is given.
struct StepFace: View {
    var exercise: Exercise
    var place: Int
    var set: StepSet

    private var look: PageLook { self.set.look }
    private func font(_ size: CGFloat, _ weight: Font.Weight? = nil) -> Font { Faces.member(look.titleFace, weight ?? look.titleWeight, false).map { .custom($0, fixedSize: size) } ?? .system(size: size, weight: .semibold) }

    var body: some View {
        let step = exercise.steps[place]
        GeometryReader { g in
            if exercise == .box { box(step, g.size) } else { senses(step, g.size) }
        }
    }

    private func image(_ i: UIImage) -> some View { Image(uiImage: i).resizable().widgetAccentedRenderingMode(.fullColor) }

    private func box(_ step: Exercise.Step, _ z: CGSize) -> some View {
        ZStack {
            image(set.art)
            VStack(spacing: 0) {
                Text(step.words).font(font(18, .semibold)).foregroundStyle(look.words.color).minimumScaleFactor(0.6)
                Text("\(step.count)").font(font(34)).foregroundStyle(look.accent.color)
            }
            .multilineTextAlignment(.center)
            // clear of the towers, which are wider than the other boxes' sides
            .padding(.vertical, PageLook.inset + 15).padding(.horizontal, PageLook.inset + (look == .minarets ? 22 : 15))
            .id(place)
            .transition(.opacity)
            // along one side with each tap, as long as a widget may move for
            image(set.marker).frame(width: 30, height: 30)
                // the bird walks and flies facing the way it goes
                .scaleEffect(x: look == .minarets && place >= 2 ? -1 : 1)
                .position(BreathBox.corner(place, in: z, inset: PageLook.inset))
                .animation(.easeInOut(duration: 2), value: place)
        }
        .frame(width: z.width, height: z.height)
    }

    private func senses(_ step: Exercise.Step, _ z: CGSize) -> some View {
        VStack(spacing: 0) {
            image(set.art).frame(width: z.width, height: LookArt.tall(look, z.width, StepSet.top))
            VStack(spacing: 2) {
                Text("\(step.count)").font(font(44)).foregroundStyle(look.accent.color).contentTransition(.numericText(countsDown: true)).frame(height: 48)
                Text(step.words).font(font(15, .semibold)).foregroundStyle(look.words.color).lineLimit(1).minimumScaleFactor(0.6).id(place).transition(.push(from: .trailing))
                HStack(spacing: 5) { ForEach(0..<5, id: \.self) { i in image(set.marker).frame(width: 17, height: 17).opacity(i < step.count ? 1 : 0.22) } }.padding(.top, 3)
            }
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .animation(.snappy(duration: 0.5), value: place)
    }
}
