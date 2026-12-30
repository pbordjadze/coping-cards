import CardKit
import PhotosUI
import SwiftUI

/// One card and everything it can become.
struct CardView: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    let id: UUID
    @State private var name = ""
    @State private var side = Side.front
    @State private var edit: Editing?
    @State private var camera = false
    @State private var choosing = false
    @State private var chosen: PhotosPickerItem?
    @State private var deleting = false
    @State private var next: Next?
    #if DEBUG
    @State private var shown = false
    #endif

    private enum Next: String, Hashable { case decorate, print }
    private struct Editing: Identifiable { let id = UUID(); var side: Side; var photo: UIImage }

    var body: some View {
        if let card = library[id] { page(card) } else { Color.clear.onAppear { dismiss() } }
    }

    private func page(_ card: SavedCard) -> some View {
        List {
            Section {
                VStack(spacing: 12) {
                    CardPicture(card: card, side: side).frame(maxWidth: .infinity).frame(height: 260)
                    if card.back != nil { Picker("Side", selection: $side) { Text("Front").tag(Side.front); Text("Back").tag(Side.back) }.pickerStyle(.segmented) }
                }
                .listRowBackground(Color.clear)
                .listRowInsets(.init())
            }
            Section { TextField("Name this card", text: $name).onSubmit { rename() }.submitLabel(.done) }
            Section {
                ShareLink(item: Shelf.clean(id, side), preview: SharePreview(card.title)) { Label("Share the picture", systemImage: "square.and.arrow.up") }
                NavigationLink(value: Next.decorate) { Label("Decorate your phone", systemImage: "iphone.gen3") }
                NavigationLink(value: Next.print) { Label("QR code and printing", systemImage: "qrcode") }
            }
            Section {
                Button("Change how it looks", systemImage: "slider.horizontal.3") { reopen(side) }
                if card.back == nil { Menu { backSources } label: { Label("Add the back", systemImage: "rectangle.on.rectangle") } }
                Button("Delete this card", systemImage: "trash", role: .destructive) { deleting = true }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.paper)
        .navigationTitle(card.title)
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(for: Next.self) { n in switch n { case .decorate: DecorateView(id: id); case .print: PrintView(id: id) } }
        .navigationDestination(item: $next) { n in switch n { case .decorate: DecorateView(id: id); case .print: PrintView(id: id) } }
        .confirmationDialog(card.key == nil ? "Delete this card?" : "Delete this card, here and online? Printed codes will stop working.", isPresented: $deleting, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { Task { await library.delete(card) } }
        }
        .fullScreenCover(item: $edit) { e in ScanView(photo: e.photo, card: library[id], side: e.side) { saved in edit = nil; if saved != nil { side = e.side } } }
        .fullScreenCover(isPresented: $camera) { Camera { photo in camera = false; if let photo { edit = Editing(side: .back, photo: photo) } }.ignoresSafeArea() }
        .photosPicker(isPresented: $choosing, selection: $chosen, matching: .images)
        .onChange(of: chosen) { _, item in
            guard let item else { return }
            chosen = nil
            Task { if let d = try? await item.loadTransferable(type: Data.self), let photo = UIImage(data: d) { edit = Editing(side: .back, photo: photo) } else { library.problem = "That photo couldn't be opened." } }
        }
        .onAppear {
            name = card.name
            #if DEBUG
            if !shown { shown = true; next = UserDefaults.standard.string(forKey: "show").flatMap(Next.init) }
            #endif
        }
        .onDisappear { rename() }
    }

    @ViewBuilder private var backSources: some View {
        if UIImagePickerController.isSourceTypeAvailable(.camera) { Button("Take a photo", systemImage: "camera") { camera = true } }
        Button("Choose a photo", systemImage: "photo") { choosing = true }
    }

    private func rename() {
        guard var card = library[id], card.name != name else { return }
        card.name = name
        library.keep(card)
    }

    private func reopen(_ side: Side) {
        guard let photo = UIImage(contentsOfFile: Shelf.photo(id, side).path) else { library.problem = "This card's photo couldn't be opened."; return }
        edit = Editing(side: side, photo: photo)
    }
}
