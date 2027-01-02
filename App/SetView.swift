import SwiftUI

/// What is in a pack or in a client's set, in the order it is read or turned through. Both look and work the same.
struct SetView: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    let id: UUID
    @State private var picking = false
    @State private var sending = false
    @State private var renaming = false
    @State private var reading: Reader.Open?
    @State private var deleting = false
    @State private var name = ""

    private var pack: Pack? { library.pack(id) }
    private var client: Client? { library.client(id) }
    private var kind: Naming { client == nil ? .pack : .client }
    private var title: String { pack?.name ?? client?.name ?? "" }
    private var pages: [Client.Page] { pack?.pages ?? client?.pages ?? [] }

    private func keep(_ pages: [Client.Page]) {
        if var p = pack { p.pages = pages; library.keep(p) } else if var c = client { c.pages = pages; library.keep(c) }
    }

    var body: some View {
        if pack == nil, client == nil { Theme.paper.ignoresSafeArea().onAppear { dismiss() } } else { page }
    }

    private var page: some View {
        list
            .overlay {
                if pages.isEmpty {
                    Nothing(title: "Nothing here yet", words: "Add cards and handouts from your library.", button: "Add from library") { picking = true }
                }
            }
            .background(Theme.paper)
            .foot { if !pages.isEmpty { SetButtons { reading = Reader.Open(leaves: library.leaves(pages)) } send: { sending = true } } }
            .fullScreenCover(item: $reading) { Reader($0) }
            .toolbar(.hidden, for: .tabBar)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    if !pages.isEmpty {
                        Button("Add", systemImage: "plus") { picking = true }
                    }
                    Menu("More", systemImage: "ellipsis") {
                        Button("Rename", systemImage: "pencil") { name = title; renaming = true }
                        Section { Button("Delete \(kind.rawValue)…", systemImage: "trash", role: .destructive) { deleting = true } }
                    }
                    .confirmationDialog(kind.farewell(title), isPresented: $deleting, titleVisibility: .visible) {
                        Button("Delete", role: .destructive) { if let pack { library.delete(pack) } else if let client { library.delete(client) } }
                    }
                }
            }
            .sheet(isPresented: $picking) {
                PickView(title: "Add", taken: Set(pages)) { p in keep(pages.contains(p) ? pages.filter { $0 != p } : pages + [p]) }
            }
            #if DEBUG
            .onAppear { if UserDefaults.standard.string(forKey: "show") == "through" { reading = Reader.Open(leaves: library.leaves(pages), first: 1) } }
            #endif
            // never the client's name: these are what the files are called
            .sheet(isPresented: $sending) { SendView(pages: pages, name: pack?.name ?? "Cards and handouts", pack: pack) }
            .alert("Rename", isPresented: $renaming) {
                TextField(kind.hint, text: $name)
                Button("Save") {
                    let plain = name.trimmingCharacters(in: .whitespaces)
                    if plain.isEmpty { return }
                    if var p = pack { p.name = plain; library.keep(p) } else if var c = client { c.name = plain; library.keep(c) }
                }
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                Button("Cancel", role: .cancel) {}
            }
    }

    private var list: some View {
        List {
            Section {
                ForEach(pages, id: \.self) { p in
                    NavigationLink(value: Spot.page(p)) { row(p) }
                        .listRowBackground(Theme.surface)
                        .swipeActions { Button("Remove", systemImage: "minus.circle") { remove(p) }.tint(.red) }
                        .contextMenu {
                            FavoriteButton(page: p)
                            if let h = library.handout(p.id) {
                                Picker("Type", selection: Binding { h.sort } set: { var now = h; now.material = $0; library.keep(now) }) { ForEach(Genre.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.menu)
                            }
                            Button("Remove from this \(kind.rawValue)", systemImage: "minus.circle") { remove(p) }
                        }
                }
                .onMove { from, to in var now = pages; now.move(fromOffsets: from, toOffset: to); keep(now) }
            } footer: { if !pages.isEmpty { Text("Drag to reorder. Swipe to remove; it stays in your library.").font(.app(.footnote)) } }
        }
        .scrollContentBackground(.hidden)
    }

    private func remove(_ p: Client.Page) { withAnimation { keep(pages.filter { $0 != p }) } }

    private func row(_ p: Client.Page) -> some View {
        HStack(spacing: 16) {
            Group { if let card = library[p.id] { CardPicture(card: card, side: .front) } else if let h = library.handout(p.id) { HandoutPicture(handout: h) } }.frame(width: 84, height: 72)
            VStack(alignment: .leading, spacing: 2) {
                Text(library[p.id]?.title ?? library.handout(p.id)?.name ?? "").font(.display(.headline, weight: .semibold))
                Text(library.handout(p.id)?.filling == true ? "Filled in" : library[p.id] != nil ? "Card" : "Handout").font(.app(.subheadline)).foregroundStyle(Theme.quiet)
            }
        }
        .padding(.vertical, 4)
    }
}

/// A place with nothing in it, and the one thing to do about that.
struct Nothing: View {
    var title: String
    var words: String
    var button: String
    var tap: () -> Void
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        ContentUnavailableView {
            VStack(spacing: 30) {
                // large words need the room more
                if !type.isAccessibilitySize { NightCard().frame(width: 190) }
                Text(title).font(.display(.title2))
            }
        } description: { Text(words).font(.app(.subheadline)) } actions: {
            Button(action: tap) { MainLabel(button) }.mainButton()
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
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 18, alignment: .top)], spacing: 24) {
                    ForEach(cardsOnly ? library.scanned : library.cards) { card in pick(library.page(card.id)) { CardTile(card: card) } }
                    if !cardsOnly { ForEach(library.sheets) { h in pick(.handout(h.id)) { HandoutTile(handout: h) } } }
                }
                .padding(20)
            }
            .overlay { if library.cards.isEmpty, cardsOnly || library.handouts.isEmpty { ContentUnavailableView("Your library is empty", systemImage: "square.grid.2x2", description: Text("Scan a card or make a handout first.").font(.app(.subheadline))) } }
            .background(Theme.paper)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", systemImage: "checkmark") { dismiss() } } }
        }
    }

    private func pick(_ p: Client.Page, @ViewBuilder _ tile: () -> some View) -> some View {
        Button { tap(p) } label: {
            tile().overlay(alignment: .topTrailing) { if taken.contains(p) { Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(.white, Theme.signature).shadow(radius: 2).padding(10).accessibilityHidden(true) } }
        }
        .buttonStyle(Pressable())
        .accessibilityAddTraits(taken.contains(p) ? .isSelected : [])
    }
}

/// The ways to hand a pack or a client's set over.
struct SendView: View {
    @Environment(\.dismiss) private var dismiss
    var pages: [Client.Page]
    var name: String
    /// The pack these are, when they are sent as one.
    var pack: Pack?
    /// It has tools too, which are only here.
    var tools = false

    var body: some View {
        NavigationStack {
            SendList(pages: pages, name: name, pack: pack, tools: tools)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Pictures for a phone, pages for paper, or the things themselves for someone else with the app.
struct SendList: View {
    @Environment(Library.self) private var library
    var pages: [Client.Page]
    var name: String
    var pack: Pack?
    /// One thing by itself has its own page for printing, which shows it first; and a card, one for its code.
    var prints = true
    var codes = false
    var tools = false
    @State private var pictures: [URL] = []
    @State private var pdf: URL?
    @State private var parcel: URL?
    @State private var ready = false

    var body: some View {
        List {
            Section {
                ShareLink(items: pictures) { Choice(title: pages.count == 1 ? "As a picture" : "As pictures", note: "For a text message", icon: "message") }.disabled(pictures.isEmpty)
                ShareLink(items: [pdf].compactMap { $0 }) { Choice(title: "As a PDF", note: "For email, or to keep", icon: "doc.richtext") }.disabled(pdf == nil)
                ShareLink(items: [parcel].compactMap { $0 }) { Choice(title: "For someone with this app", note: "They can make widgets from it too", icon: "square.grid.2x2") }.disabled(parcel == nil)
                if codes { NavigationLink(value: UseView.Next.code) { Choice(title: "As a QR code", note: "They scan it, and the card opens on their phone", icon: "qrcode") } }
                if !prints { NavigationLink(value: UseView.Next.print) { Choice(title: "Print", icon: "printer") } }
                if prints { Button { if let pdf { printOut(pdf, name) } } label: { Choice(title: "Print", icon: "printer") }.disabled(pdf == nil) }
            } footer: { if ready, pictures.isEmpty, pdf == nil { Text("These couldn't be made. Is the iPhone full?") } else if pack != nil { Text(tools ? "The cards and handouts go; the tools stay in the app. In a group text, everyone sees each other's number." : "In a group text, everyone sees each other's number.") } }
            if !ready { MoonWait(words: "Getting it ready").frame(maxWidth: .infinity).listRowBackground(Color.clear) }
        }
        .animation(.settle, value: ready)
        .scrollContentBackground(.hidden)
        .background(Theme.paper)
        .navigationTitle("Send or print")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard !ready else { return }
            await library.settle(pages)
            // let the sheet arrive before the drawing starts
            try? await Task.sleep(for: .milliseconds(350))
            pictures = Press.pictures(pages, library)
            await Task.yield()
            pdf = Press.pdf(pages, named: name, library)
            await Task.yield()
            parcel = Parcel(pages, library, pack: pack).write(named: name)
            ready = true
        }
    }
}

/// The iPhone's own print sheet.
@MainActor func printOut(_ url: URL, _ name: String) {
    let c = UIPrintInteractionController.shared, info = UIPrintInfo.printInfo()
    info.jobName = name
    info.outputType = .general
    c.printInfo = info
    c.printingItem = url
    c.present(animated: true)
}
