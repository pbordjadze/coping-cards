import SwiftUI

/// One client's set, in the order it's read.
struct ClientView: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    let id: UUID
    @State private var picking = false
    @State private var sending = false
    @State private var renaming = false
    @State private var name = ""
    @State private var deleting = false

    var body: some View {
        if let client = library.client(id) { page(client) } else { Color.clear.onAppear { dismiss() } }
    }

    private func page(_ client: Client) -> some View {
        List {
            ForEach(client.pages, id: \.self) { p in
                NavigationLink(value: Spot.page(p)) { row(p) }
                    .listRowBackground(Theme.surface)
            }
            .onMove { from, to in var c = client; c.pages.move(fromOffsets: from, toOffset: to); library.keep(c) }
            .onDelete { gone in var c = client; c.pages.remove(atOffsets: gone); library.keep(c) }
        }
        .scrollContentBackground(.hidden)
        .overlay {
            if client.pages.isEmpty {
                ContentUnavailableView {
                    Text("Nothing here yet").font(.display(.title2))
                } description: { Text("Add cards and handouts from your library.") } actions: {
                    Button("Add") { picking = true }.buttonStyle(.glassProminent).tint(Theme.signature).controlSize(.large)
                }
            }
        }
        .background(Theme.paper)
        .navigationTitle(client.name)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if !client.pages.isEmpty {
                    Button("Add", systemImage: "plus") { picking = true }
                    Button("Share", systemImage: "square.and.arrow.up") { sending = true }
                }
                Menu("More", systemImage: "ellipsis") {
                    Button("Rename", systemImage: "pencil") { name = client.name; renaming = true }
                    Button("Delete client…", systemImage: "trash", role: .destructive) { deleting = true }
                }
                .confirmationDialog("Delete this client's set? The cards and handouts stay in your library.", isPresented: $deleting, titleVisibility: .visible) {
                    Button("Delete", role: .destructive) { library.delete(client) }
                }
            }
        }
        .sheet(isPresented: $picking) {
            PickView(title: "Add to the set", taken: Set(client.pages)) { p in
                var c = library.client(id) ?? client
                if let i = c.pages.firstIndex(of: p) { c.pages.remove(at: i) } else { c.pages.append(p) }
                library.keep(c)
            }
        }
        // never the client's name: these are what the files are called
        .sheet(isPresented: $sending) { SendView(pages: client.pages, name: "Cards and handouts") }
        .alert("Rename", isPresented: $renaming) {
            TextField("Nickname or initials", text: $name)
            Button("Save") { var c = client; c.name = name.trimmingCharacters(in: .whitespaces); if !c.name.isEmpty { library.keep(c) } }
            Button("Cancel", role: .cancel) {}
        }
    }

    @ViewBuilder private func row(_ p: Client.Page) -> some View {
        if let card = library[p.id] { HStack(spacing: 16) { CardPicture(card: card, side: .front).frame(width: 76, height: 72); Text(card.title).font(.display(.headline, weight: .semibold)) } } else if let h = library.handout(p.id) { HStack(spacing: 16) { HandoutPicture(handout: h).frame(width: 76, height: 72); Text(h.name).font(.display(.headline, weight: .semibold)) } }
    }
}

/// Picks from the library. What's already taken shows a check, and a tap on it takes it back out.
struct PickView: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    var title: String
    var taken: Set<Client.Page>
    var cardsOnly = false
    var tap: (Client.Page) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 18, alignment: .top)], spacing: 24) {
                    ForEach(cardsOnly ? library.scanned : library.cards) { card in pick(library.page(card.id)) { CardTile(card: card) } }
                    if !cardsOnly { ForEach(library.sheets) { h in pick(.handout(h.id)) { HandoutTile(handout: h) } } }
                }
                .padding(20)
            }
            .overlay { if library.cards.isEmpty, cardsOnly || library.handouts.isEmpty { ContentUnavailableView("Your library is empty", systemImage: "square.grid.2x2", description: Text("Scan a card or make a handout first.")) } }
            .background(Theme.paper)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", systemImage: "checkmark") { dismiss() } } }
        }
    }

    private func pick(_ p: Client.Page, @ViewBuilder _ tile: () -> some View) -> some View {
        Button { tap(p) } label: {
            tile().overlay(alignment: .topTrailing) { if taken.contains(p) { Gem().frame(width: 26, height: 26).shadow(radius: 2).padding(10) } }
        }
        .buttonStyle(Pressable())
        .accessibilityAddTraits(taken.contains(p) ? .isSelected : [])
    }
}

/// Two ways to hand things over: pictures for a phone, or pages for paper.
struct SendView: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    var pages: [Client.Page]
    var name: String
    /// The pack these are, when they are sent as one.
    var pack: Pack?
    @State private var pictures: [URL] = []
    @State private var pdf: URL?
    @State private var parcel: URL?
    @State private var ready = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ShareLink(items: pictures) { row("Send to a phone", "Pictures that read well in Messages", "message") }.disabled(pictures.isEmpty)
                    if let pdf { ShareLink(item: pdf) { row("Send as a PDF", "Full pages, to keep or email", "doc.richtext") } }
                    Button { if let pdf { print(pdf) } } label: { row("Print", "On \(Press.paper.width == 612 ? "letter" : "A4") paper", "printer") }.disabled(pdf == nil)
                    if let parcel { ShareLink(item: parcel) { row("Send to someone with the app", "To keep, and make wallpapers and widgets from", "shippingbox") } }
                } footer: { if ready, pictures.isEmpty, pdf == nil { Text("These couldn't be made. Is the iPhone full?") } }
            }
            .overlay { if !ready { GemWait() } }
            .navigationTitle("Share")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .task {
            await library.settle(pages)
            // let the sheet arrive before the drawing starts
            try? await Task.sleep(for: .milliseconds(350))
            pictures = Press.pictures(pages, library)
            pdf = Press.pdf(pages, named: name, library)
            parcel = Parcel(pages, library, pack: pack).write(named: name)
            ready = true
        }
    }

    private func row(_ title: String, _ note: String, _ icon: String) -> some View {
        Label { VStack(alignment: .leading, spacing: 2) { Text(title).foregroundStyle(.primary); Text(note).font(.subheadline).foregroundStyle(Theme.quiet) } } icon: { Image(systemName: icon) }
            .padding(.vertical, 6)
    }

    private func print(_ url: URL) {
        let c = UIPrintInteractionController.shared, info = UIPrintInfo.printInfo()
        info.jobName = name
        info.outputType = .general
        c.printInfo = info
        c.printingItem = url
        c.present(animated: true)
    }
}
