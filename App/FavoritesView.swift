import SwiftUI

/// What someone reaches for most: cards, handouts and templates, by type of material.
struct FavoritesView: View {
    @Environment(Library.self) private var library
    @State private var path: [Client.Page] = []

    private var templates: [Handout] { Template.pages.filter { library.favorites.contains(.handout($0.id)) } }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if library.favorites.isEmpty {
                    ContentUnavailableView {
                        VStack(spacing: 16) { Gem().frame(width: 44, height: 44); Text("Keep the good ones close").font(.display(.title)) }
                    } description: { Text("Touch and hold a card or handout, then tap Favorite.") }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 32) {
                            ByMaterial(handouts: library.handouts(in: library.favorites) + templates, cards: library.cards(in: library.favorites),
                                       card: { c in AnyView(tile(.card(c.id)) { CardTile(card: c) }) }, item: { h in tile(.handout(h.id)) { HandoutTile(handout: h) } })
                        }
                        .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 40)
                    }
                    .animation(.snappy, value: library.favorites)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.paper)
            .navigationTitle("Favorites")
            .navigationDestination(for: Client.Page.self) { p in switch p { case .card(let id): CardView(id: id); case .handout(let id): HandoutView(id: id) } }
        }
    }

    private func tile(_ p: Client.Page, @ViewBuilder _ label: () -> some View) -> some View {
        Button { open(p) } label: { label() }
            .buttonStyle(Pressable())
            .contextMenu { FavoriteButton(page: p) }
    }

    /// A template is copied to be used; anything else opens as it is.
    private func open(_ p: Client.Page) {
        guard let t = templates.first(where: { .handout($0.id) == p }) else { path.append(p); return }
        let mine = t.copied()
        library.keep(mine)
        path.append(.handout(mine.id))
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
