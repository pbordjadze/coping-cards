import SwiftUI

/// Makes something a favorite, or lets it go.
struct FavoriteButton: View {
    @Environment(Library.self) private var library
    var page: Client.Page
    var body: some View {
        let on = library.favorites.contains(page)
        Button(on ? "Remove from Favorites" : "Favorite", systemImage: on ? "heart.slash" : "heart") { withAnimation(.snappy) { library.favor(page) } }
    }
}

/// The same in plain sight: a heart that turns into the gem a favorite wears everywhere else.
struct FavoriteToggle: View {
    @Environment(Library.self) private var library
    var page: Client.Page
    var body: some View {
        let on = library.favorites.contains(page)
        Button { withAnimation(.snappy) { library.favor(page) } } label: {
            if on { Gem().frame(width: 22, height: 22) } else { Image(systemName: "heart") }
        }
        .sensoryFeedback(.selection, trigger: on)
        .accessibilityLabel("Favorite").accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A gem stuck on the corner of a favorite.
private struct Favored: ViewModifier {
    @Environment(Library.self) private var library
    var page: Client.Page
    func body(content: Content) -> some View {
        let on = library.favorites.contains(page)
        content
            .overlay(alignment: .topTrailing) { if on { Gem().frame(width: 20, height: 20).shadow(color: .black.opacity(0.25), radius: 2, y: 1).padding(10).transition(.scale(scale: 2.4).combined(with: .opacity)) } }
            .accessibilityValue(on ? "Favorite" : "")
    }
}

extension View {
    func favored(_ page: Client.Page) -> some View { modifier(Favored(page: page)) }
}
