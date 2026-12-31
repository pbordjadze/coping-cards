import SwiftUI

/// The people a therapist puts sets together for.
struct ClientsView: View {
    @Environment(Library.self) private var library
    @State private var path: [UUID] = []
    @State private var naming = false
    @State private var name = ""

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if library.clients.isEmpty {
                    ContentUnavailableView {
                        Text("A set for each client").font(.display(.title))
                    } description: {
                        Text("Put their cards and handouts together, then send or print them all at once.")
                    } actions: {
                        Button { naming = true } label: { Text("New client").font(.headline).frame(minWidth: 180).padding(.vertical, 4) }
                            .buttonStyle(.glassProminent).tint(Theme.signature).controlSize(.large)
                    }
                } else {
                    List(library.clients) { client in
                        NavigationLink(value: client.id) {
                            HStack(spacing: 18) {
                                Fan(pages: client.pages).frame(width: 84, height: 72)
                                Text(client.name).font(.display(.title3, weight: .semibold))
                            }
                            .padding(.vertical, 8)
                            .accessibilityElement(children: .combine)
                                .accessibilityValue("\(client.pages.count) things")
                        }
                        .listRowBackground(Theme.surface)
                    }
                    .scrollContentBackground(.hidden)
                }
            }
            .background(Theme.paper)
            .navigationTitle("Clients")
            .navigationDestination(for: UUID.self) { ClientView(id: $0) }
            .toolbar { if !library.clients.isEmpty { ToolbarItem(placement: .primaryAction) { Button("New client", systemImage: "plus") { naming = true } } } }
        }
        .alert("New client", isPresented: $naming) {
            TextField("Nickname or initials", text: $name)
            Button("Add") {
                let client = Client(name: name.trimmingCharacters(in: .whitespaces))
                name = ""
                guard !client.name.isEmpty else { return }
                library.keep(client)
                path = [client.id]
            }
            Button("Cancel", role: .cancel) { name = "" }
        } message: { Text("It stays on this iPhone and is never on what you send.") }
        #if DEBUG
        .onChange(of: library.filled, initial: true) { if library.filled, UserDefaults.standard.string(forKey: "show") == "client", let c = library.clients.first { path = [c.id] } }
        #endif
    }
}

/// The first few things in a set, fanned and taped together.
private struct Fan: View {
    @Environment(Library.self) private var library
    var pages: [Client.Page]
    var body: some View {
        let some = Array(pages.prefix(3).enumerated())
        ZStack {
            ForEach(some.reversed(), id: \.element) { i, p in
                Group {
                    switch p {
                    case .card(let id): if let card = library[id] { CardPicture(card: card, side: .front) }
                    case .handout(let id): if let h = library.handout(id) { HandoutPicture(handout: h) }
                    }
                }
                .frame(width: 66, height: 60)
                .rotationEffect(.degrees([-3, 6, -9][i]))
                .offset(x: [0, 7, -7][i], y: [4, 1, 1][i])
            }
            if let first = pages.first { Tape(for: first.id).frame(width: 32, height: 10).rotationEffect(.degrees(-4)).offset(y: 5 - tall(first) / 2) }
        }
        .accessibilityHidden(true)
    }

    /// How tall the top one is in its 66 by 60, so the tape holds its edge.
    private func tall(_ p: Client.Page) -> CGFloat {
        guard case .card(let id) = p, let s = library[id]?.front, s.upright == (s.turn % 2 == 1) else { return 60 }
        return min(60, 66 / s.size.ratio)
    }
}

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
                NavigationLink { opened(p) } label: { row(p) }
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

    @ViewBuilder private func opened(_ p: Client.Page) -> some View {
        switch p { case .card(let id): CardView(id: id); case .handout(let id): HandoutView(id: id) }
    }

    @ViewBuilder private func row(_ p: Client.Page) -> some View {
        switch p {
        case .card(let id): if let card = library[id] { HStack(spacing: 16) { CardPicture(card: card, side: .front).frame(width: 76, height: 72); Text(card.title).font(.display(.headline, weight: .semibold)) } }
        case .handout(let id): if let h = library.handout(id) { HStack(spacing: 16) { HandoutPicture(handout: h).frame(width: 76, height: 72); Text(h.name).font(.display(.headline, weight: .semibold)) } }
        }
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
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 18)], spacing: 24) {
                    ForEach(library.cards) { card in pick(.card(card.id)) { CardTile(card: card) } }
                    if !cardsOnly { ForEach(library.handouts) { h in pick(.handout(h.id)) { HandoutTile(handout: h) } } }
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
            // let the sheet arrive before the drawing starts
            try? await Task.sleep(for: .milliseconds(350))
            pictures = Press.pictures(pages, library)
            pdf = Press.pdf(pages, named: name, library)
            parcel = Parcel(pages, library).write(named: name)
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
