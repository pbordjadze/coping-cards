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

/// The app's places: what you have, making something new, and tools for the moment.
struct HomeView: View {
    @Environment(Library.self) private var library
    @State private var parcel: Parcel?

    enum Place: Hashable {
        case library, create, exercises
        static var first: Place {
            let show = UserDefaults.standard.string(forKey: "show") ?? ""
            return ["create", "scan", "looks"].contains(show) ? .create : show == "exercises" || Tool.named(show) != nil || show.hasSuffix("guide") ? .exercises : .library
        }
    }

    var body: some View {
        @Bindable var library = library
        TabView(selection: $library.place) {
            Tab("Library", systemImage: "square.grid.2x2", value: Place.library) { ShelfView() }
            Tab("Create", systemImage: "plus.square.on.square", value: Place.create) { CreateView() }
            Tab("Tools", systemImage: "wind", value: Place.exercises) { ToolsView() }
        }
        .onOpenURL { url in
            library.place = .library
            guard url.isFileURL else { if let id = UUID(uuidString: url.lastPathComponent), library[id] != nil { library.show(.page(library.page(id))) }; return }
            if let p = Parcel.read(url) { parcel = p } else { library.problem = "That file couldn't be opened." }
        }
        .sheet(item: $parcel) { ParcelView(parcel: $0) }
        .alert("Something went wrong", isPresented: Binding { library.problem != nil } set: { if !$0 { library.problem = nil } }) {} message: { Text(library.problem ?? "") }
        .task {
            #if DEBUG
            await library.fillForPictures()
            #endif
            library.tellWidgets()
            await library.pressTheRest()
            await library.readTheRest()
        }
    }
}
