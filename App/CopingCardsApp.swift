import SwiftUI

@main
struct CopingCardsApp: App {
    @State private var library = Library()
    init() { Theme.styleTitles() }
    var body: some Scene {
        WindowGroup {
            HomeView()
                .environment(library)
                .tint(Theme.accent)
        }
    }
}

/// The app's places: what you've made, what you reach for, packs to work from, and who it's for.
struct HomeView: View {
    @Environment(Library.self) private var library
    @State private var place = Place.first

    @State private var parcel: Parcel?

    private enum Place: Hashable {
        case library, favorites, packs, clients
        static var first: Place {
            let show = UserDefaults.standard.string(forKey: "show") ?? ""
            return show.hasPrefix("client") ? .clients : show.hasPrefix("pack") ? .packs : show == "favorites" ? .favorites : .library
        }
    }

    var body: some View {
        @Bindable var library = library
        TabView(selection: $place) {
            Tab("Library", systemImage: "square.grid.2x2", value: Place.library) { ShelfView() }
            Tab("Favorites", systemImage: "heart", value: Place.favorites) { FavoritesView() }
            Tab("Packs", systemImage: "shippingbox", value: Place.packs) { PacksView() }
            Tab("Clients", systemImage: "person.2", value: Place.clients) { ClientsView() }
        }
        .onOpenURL { url in
            place = .library
            guard url.isFileURL else { library.asked = UUID(uuidString: url.lastPathComponent); return }
            if let p = Parcel.read(url) { parcel = p } else { library.problem = "That file couldn't be opened." }
        }
        .sheet(item: $parcel) { ParcelView(parcel: $0) }
        .alert("Something went wrong", isPresented: Binding { library.problem != nil } set: { if !$0 { library.problem = nil } }) {} message: { Text(library.problem ?? "") }
        #if DEBUG
        .task { await library.fillForPictures() }
        #endif
    }
}
