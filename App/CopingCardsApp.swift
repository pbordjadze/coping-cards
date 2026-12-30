import SwiftUI

@main
struct CopingCardsApp: App {
    @State private var library = Library()
    var body: some Scene {
        WindowGroup {
            ShelfView()
                .environment(library)
                .tint(Color(red: 0.36, green: 0.27, blue: 0.62))
        }
    }
}
