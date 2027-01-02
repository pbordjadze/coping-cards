import SwiftUI

/// What opens over a card or handout: handing it over, putting it on a phone, or putting it with others.
struct UseView: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    let page: Client.Page
    var first: Next

    /// `printed` is a print that carries its QR code.
    enum Next: String, Hashable { case widget, wallpaper, send, print, printed, code, add }

    private var id: UUID { page.id }

    var body: some View {
        NavigationStack {
            place(first)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } } }
                .navigationDestination(for: Next.self) { place($0) }
        }
    }

    @ViewBuilder private func place(_ n: Next) -> some View {
        switch n {
        case .widget: DecorateView(id: id, widgets: true)
        case .wallpaper: DecorateView(id: id, widgets: false)
        case .send: SendList(pages: [page], name: library[id]?.title ?? library.handout(id)?.name ?? "", prints: false, codes: library[id] != nil || library.handout(id)?.isCard == true)
        case .print: if library[id] == nil { PagePrint(id: id) } else { PrintView(id: id) }
        case .printed: PrintView(id: id, sheet: .handouts)
        case .code: CodePage(id: id)
        case .add: AddToView(page: page)
        }
    }
}

/// A row that names something to do, with a second line only where the name leaves a question.
struct Choice: View {
    var title: String
    var note = ""
    var icon: String
    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) { Text(title).foregroundStyle(Color.primary); if !note.isEmpty { Text(note).font(.app(.subheadline)).foregroundStyle(Theme.quiet) } }
        } icon: { Image(systemName: icon).foregroundStyle(.tint) }
            .padding(.vertical, 4)
    }
}

/// What is under a card or a handout. The one thing it is most for comes first: doing it, writing on it, or else putting
/// it on a phone. Sending it is always beside that, in plain sight.
struct UseButtons<Main: View>: View {
    var card: Bool
    var tap: (UseView.Next) -> Void
    /// Nothing, when it is only to look at.
    private var main: Main?

    init(card: Bool, tap: @escaping (UseView.Next) -> Void, @ViewBuilder main: () -> Main) { self.card = card; self.tap = tap; self.main = main() }
    init(card: Bool, tap: @escaping (UseView.Next) -> Void) where Main == EmptyView { self.card = card; self.tap = tap }

    var body: some View {
        VStack(spacing: 10) {
            if let main, card { main.mainButton() }
            HStack(spacing: 12) {
                if main == nil, !card { Button { tap(.send) } label: { MainLabel("Send or print") }.mainButton() } else { Button { tap(.send) } label: { FootLabel("Send or print") }.sideButton() }
                if let main, !card { main.mainButton() } else if card {
                    let phone = Button { tap(.widget) } label: { FootLabel("Widget or wallpaper") }
                    if main == nil { phone.mainButton() } else { phone.sideButton() }
                }
            }
        }
        .twoUp()
    }
}

/// Under a pack, whoever made it, and a client's set.
struct SetButtons: View {
    var look: () -> Void
    var send: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            Button(action: look) { FootLabel("Look through") }.sideButton()
            Button(action: send) { FootLabel("Send or print", wide: true) }.mainButton()
        }
        .twoUp()
    }
}

/// The packs and clients a thing is in, and any other it could be.
struct AddToView: View {
    @Environment(Library.self) private var library
    let page: Client.Page
    @State private var naming: Naming?

    var body: some View {
        List {
            Section(named: "Packs") {
                ForEach(library.packs) { p in
                    row(p.name, p.pages.contains(page)) { var now = p; flip(&now.pages); library.keep(now) }
                }
                Button("New pack", systemImage: "plus") { naming = .pack }
            }
            Section(named: "Clients") {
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
