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
    @AppStorage(PageLook.chosen) private var wears = ""

    enum Place: Hashable {
        case library, create, exercises
        static var first: Place {
            let show = UserDefaults.standard.string(forKey: "show") ?? ""
            return ["create", "scan"].contains(show) ? .create : show == "exercises" || Tool.named(show) != nil || show.hasSuffix("guide") ? .exercises : .library
        }
    }

    var body: some View {
        @Bindable var library = library
        TabView(selection: $library.place) {
            Tab("Library", systemImage: "square.grid.2x2", value: Place.library) { ShelfView() }
            Tab("Create", systemImage: "plus.square.on.square", value: Place.create) { CreateView() }
            Tab("Tools", systemImage: "wind", value: Place.exercises) { ToolsView() }
        }
        // the tab bar goes with the screen it is under
        .tint(library.place == .create ? PageLook(rawValue: wears)?.accent.color ?? Theme.accent : Theme.accent)
        .onOpenURL { url in
            library.place = .library
            guard url.isFileURL else { if let id = UUID(uuidString: url.lastPathComponent), library[id] != nil { library.show(.page(library.page(id))) }; return }
            if let p = Parcel.read(url) { parcel = p } else { library.problem = "That file couldn't be opened." }
        }
        .sheet(item: $parcel) { ParcelView(parcel: $0) }
        // something new is made over everything, and lands in the library when it is done
        .fullScreenCover(item: $library.making) { new in NavigationStack { HandoutView(id: new.id, new: true) } }
        .onChange(of: library.problem, initial: true) { _, words in
            guard let words else { return }
            library.problem = nil
            Task { await say(words) }
        }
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
