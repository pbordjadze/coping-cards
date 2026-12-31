import SwiftUI

/// What someone reaches for most, in a row: cards, handouts and templates. It can sit on any screen.
struct FavoritesRow: View {
    @Environment(Library.self) private var library
    var open: (Client.Page) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            GridHeading(text: "Favorites").padding(.horizontal, 20)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 16) {
                    ForEach(library.favorites, id: \.self) { p in
                        Button { tap(p) } label: { picture(p).frame(width: 132) }
                            .buttonStyle(Pressable())
                            .contextMenu { FavoriteButton(page: p) }
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 12)
            }
            .scrollClipDisabled()
        }
    }

    @ViewBuilder private func picture(_ p: Client.Page) -> some View {
        switch p {
        case .card(let id): if let card = library[id] { CardTile(card: card) }
        case .handout(let id): if let h = library.handout(id) ?? template(id) { HandoutTile(handout: h) }
        }
    }

    private func template(_ id: UUID) -> Handout? { Template.pages.first { $0.id == id } }

    /// A template is copied to be used; anything else opens as it is.
    private func tap(_ p: Client.Page) {
        guard case .handout(let id) = p, let t = template(id) else { open(p); return }
        let mine = t.copied()
        library.keep(mine)
        open(.handout(mine.id))
    }
}

/// Makes something a favorite, or lets it go.
struct FavoriteButton: View {
    @Environment(Library.self) private var library
    var page: Client.Page
    var body: some View {
        let on = library.favorites.contains(page)
        Button(on ? "Remove from Favorites" : "Favorite", systemImage: on ? "heart.slash" : "heart") { withAnimation(.snappy) { library.favor(page) } }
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
