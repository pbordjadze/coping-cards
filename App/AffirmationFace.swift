import SwiftUI
import WidgetKit

/// One affirmation in its look, for the app and the widget alike. It fills whatever it is given.
struct AffirmationFace: View {
    var words: String
    var look: PageLook?
    /// How tall the art is, as a share of the width.
    var art: CGFloat
    /// The art already drawn, where drawing it each time would be too much.
    var picture: UIImage?
    var size: CGFloat = 20

    private var font: Font {
        look.flatMap { Faces.member($0.titleFace, .semibold, false) }.map { .custom($0, fixedSize: size) } ?? .system(size: size, weight: .semibold, design: .serif)
    }

    var body: some View {
        GeometryReader { g in
            VStack(spacing: 0) {
                if let look {
                    if let picture { Image(uiImage: picture).resizable().widgetAccentedRenderingMode(.fullColor).frame(width: g.size.width, height: LookArt.tall(look, g.size.width, art)) } else { LookArt(look: look, wide: g.size.width, about: art) }
                } else {
                    Tape(.moonlight, seed: 3).frame(width: min(64, g.size.width * 0.34), height: min(18, g.size.width * 0.1)).rotationEffect(.degrees(-3)).padding(.top, 14)
                }
                Text(words)
                    .font(font)
                    .foregroundStyle(look?.words.color ?? .primary)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .id(words)
                    .transition(.push(from: .trailing))
            }
        }
    }
}
