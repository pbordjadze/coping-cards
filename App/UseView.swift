import SwiftUI

/// Everything a card or handout can become, in one place and one step deep. Scanned or typed, a card has all of it.
struct UseView: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    let page: Client.Page
    var first: Next?
    @State private var path: [Next] = []
    /// Whether a page that isn't a card would fit on one; nothing until it has been tried.
    @State private var fits: Bool?

    /// `printed` is a print that carries its QR code.
    enum Next: String, Hashable { case widget, wallpaper, send, print, printed, code, add }

    private var id: UUID { page.id }
    private var name: String { library[id]?.title ?? library.handout(id)?.name ?? "" }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if library[id] != nil {
                    Section {
                        go(.widget, "Widget", "square.grid.2x2")
                        go(.wallpaper, "Wallpaper", "iphone.gen3")
                    } header: { Text("On a phone") } footer: { if library[id]?.long == true { Text("There's a lot on this card, so its words will be small. The large widget reads best.") } }
                }
                Section("Give it to someone") {
                    go(.send, "Send", "square.and.arrow.up", "In a text or an email")
                    go(.print, "Print", "printer")
                    if library[id] != nil { go(.code, "QR code", "qrcode", "They scan it, and the card opens on their phone") }
                }
                if library[id] == nil {
                    Section("Fill it in") {
                        Button {
                            guard let h = library.handout(id) else { return }
                            let copy = library.duplicate(h)
                            dismiss()
                            library.show(.edit(copy.id))
                        } label: { Choice(title: "Type on a copy", note: "This one stays as it is", icon: "square.and.pencil") }
                    }
                }
                Section { go(.add, "Add to a pack or client", "tray.and.arrow.down", inside) } header: { Text("Keep it with others") }
                if library[id] == nil { asACard }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.paper)
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } } }
            .navigationDestination(for: Next.self) { n in
                switch n {
                case .widget: DecorateView(id: id, widgets: true)
                case .wallpaper: DecorateView(id: id, widgets: false)
                case .send: SendList(pages: [page], name: name, prints: library[id] == nil)
                case .print: if library[id] == nil { PagePrint(id: id) } else { PrintView(id: id) }
                case .printed: PrintView(id: id, sheet: .handouts)
                case .code: CodePage(id: id)
                case .add: AddToView(page: page)
                }
            }
        }
        .task {
            await library.settle([page])
            if library[id] == nil, let h = library.handout(id) { fits = Press.card(h)?.fits ?? false }
            if let first { path = [first] }
        }
    }

    /// Widgets and wallpapers are made of cards, so a page says how to become one.
    @ViewBuilder private var asACard: some View {
        if let fits {
            Section {
                if fits {
                    Button { if var h = library.handout(id) { h.material = .cards; library.keep(h) } } label: { Label("Make it a card", systemImage: "rectangle.portrait.on.rectangle.portrait") }
                } else {
                    Button {
                        guard var h = library.handout(id)?.copied() else { return }
                        h.material = .cards
                        library.keep(h)
                        dismiss()
                        library.show(.edit(h.id))
                    } label: { Label("Start a card from a copy", systemImage: "plus.rectangle.portrait") }
                }
            } header: { Text("As a card") } footer: { Text(fits ? "It's short enough to fit on one, and a card can be a widget or a wallpaper." : "A card can be a widget or a wallpaper. This page is too long for one, so shorten a copy.") }
        }
    }

    /// The packs by name, and nothing of clients: one of them may be looking on.
    private var inside: String {
        let names = library.packs.filter { $0.pages.contains(page) }.map(\.name)
        return names.isEmpty ? "" : "In \(names.formatted(.list(type: .and)))"
    }

    private func go(_ next: Next, _ title: String, _ icon: String, _ note: String = "") -> some View {
        NavigationLink(value: next) { Choice(title: title, note: note, icon: icon) }
    }
}

/// A row that names something to do, with a second line only where the name leaves a question.
struct Choice: View {
    var title: String
    var note = ""
    var icon: String
    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) { Text(title).foregroundStyle(Color.primary); if !note.isEmpty { Text(note).font(.subheadline).foregroundStyle(Theme.quiet) } }
        } icon: { Image(systemName: icon).foregroundStyle(.tint) }
            .padding(.vertical, 4)
    }
}

/// What is under a card or a handout: sending it, in plain sight, and everything else it can become.
struct UseButtons: View {
    var card: Bool
    var tap: (UseView.Next?) -> Void
    var body: some View {
        HStack(spacing: 12) {
            Button { tap(.send) } label: { Label("Send", systemImage: "square.and.arrow.up").font(.headline).lineLimit(1).minimumScaleFactor(0.7).padding(.vertical, 4) }.buttonStyle(.glass).controlSize(.large)
            Button { tap(nil) } label: { Text(card ? "Use this card" : "Use this handout").font(.headline).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 8).padding(.vertical, 4) }.mainButton()
        }
        .padding(.horizontal, 16)
    }
}

/// The packs and clients a thing is in, and any other it could be.
struct AddToView: View {
    @Environment(Library.self) private var library
    let page: Client.Page
    @State private var naming: Naming?

    var body: some View {
        List {
            Section("Packs") {
                ForEach(library.packs) { p in
                    row(p.name, p.pages.contains(page)) { var now = p; flip(&now.pages); library.keep(now) }
                }
                Button("New pack", systemImage: "plus") { naming = .pack }
            }
            Section("Clients") {
                ForEach(library.clients) { c in
                    row(c.name, c.pages.contains(page)) { var now = c; flip(&now.pages); library.keep(now) }
                }
                Button("New client", systemImage: "plus") { naming = .client }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.paper)
        .navigationTitle("Add to")
        .navigationBarTitleDisplayMode(.inline)
        .naming($naming) { kind, name in
            switch kind {
            case .pack: library.keep(Pack(name: name, pages: [page]))
            case .client: library.keep(Client(name: name, pages: [page]))
            }
        }
    }

    private func flip(_ pages: inout [Client.Page]) { if let i = pages.firstIndex(of: page) { pages.remove(at: i) } else { pages.append(page) } }

    private func row(_ name: String, _ on: Bool, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) { HStack { Text(name).foregroundStyle(Color.primary); Spacer(); if on { Image(systemName: "checkmark").fontWeight(.semibold) } } }
            .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Asking what a new pack or client is called.
enum Naming: String, Identifiable {
    case pack, client
    var id: String { rawValue }
    var hint: String { self == .client ? "Nickname or initials" : "Name" }
    /// What is asked before one is deleted.
    func farewell(_ name: String) -> String { "Delete “\(name)”? The cards and handouts in it stay in your library." }
}

private struct NamingAlert: ViewModifier {
    @Binding var what: Naming?
    var done: (Naming, String) -> Void
    @State private var name = ""

    func body(content: Content) -> some View {
        content.alert(what == .client ? "New client" : "New pack", isPresented: Binding { what != nil } set: { if !$0 { what = nil } }, presenting: what) { kind in
            TextField(kind.hint, text: $name)
            Button("Add") {
                let plain = name.trimmingCharacters(in: .whitespaces)
                name = ""
                if !plain.isEmpty { done(kind, plain) }
            }
            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            Button("Cancel", role: .cancel) { name = "" }
        } message: { kind in if kind == .client { Text("It stays on this iPhone and is never on what you send.") } }
    }
}

extension View {
    func naming(_ what: Binding<Naming?>, done: @escaping (Naming, String) -> Void) -> some View { modifier(NamingAlert(what: what, done: done)) }
}
