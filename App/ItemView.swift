import PhotosUI
import SwiftUI

/// One thing from the library, large, with what it can become under it. Cards and handouts, scanned or typed, all open
/// here; changing one is a step further, behind Edit.
struct ItemView: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    let id: UUID
    /// Opens something else in this one's place.
    var open: (Spot) -> Void
    @State private var name = ""
    @State private var side = Side.front
    @State private var edit: Editing?
    @State private var camera = false
    @State private var choosing = false
    @State private var chosen: PhotosPickerItem?
    @State private var deleting = false
    @State private var using: Using?
    @State private var renaming = false
    @State private var reading: Reader.Open?
    #if DEBUG
    @State private var shown = false
    #endif

    /// The sheet, and where it opens when that isn't its start.
    private struct Using: Identifiable { let id = UUID(); var first: UseView.Next? }
    private struct Editing: Identifiable { let id = UUID(); var side: Side; var photo: UIImage }

    private var card: SavedCard? { library[id] }
    private var handout: Handout? { library.handout(id) }

    var body: some View {
        if card == nil, handout == nil { Theme.paper.ignoresSafeArea().onAppear { dismiss() } } else { page }
    }

    private var page: some View {
        asking
            .fullScreenCover(item: $edit) { e in ScanView(photo: e.photo, card: library[id], side: e.side) { saved in edit = nil; if saved != nil { side = e.side } } }
            .fullScreenCover(isPresented: $camera) { Camera { photo in camera = false; if let photo { edit = Editing(side: .back, photo: photo) } }.ignoresSafeArea() }
            .photosPicker(isPresented: $choosing, selection: $chosen, matching: .images)
            .onChange(of: chosen) { _, item in
                guard let item else { return }
                chosen = nil
                Task { if let photo = await item.photo() { edit = Editing(side: .back, photo: photo) } else { library.problem = "That photo couldn't be opened." } }
            }
            .sheet(item: $using) { UseView(page: library.page(id), first: $0.first) }
            .onAppear {
                #if DEBUG
                if !shown { shown = true; if show == "reader" { read() }; if ["use", "usepage"].contains(show) || first != nil { using = Using(first: first) } }
                #endif
            }
    }

    private func read() { let leaves = library.leaves([library.page(id)]); reading = Reader.Open(leaves: leaves, first: side == .back && leaves.count > 1 ? 1 : 0) }

    private var asking: some View {
        picture
            .contentShape(.rect)
            .onTapGesture { read() }
            .accessibilityAction(named: "Full screen") { read() }
            .fullScreenCover(item: $reading) { Reader($0) }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.paper)
            .foot { UseButtons(card: card != nil || handout?.isCard == true) { using = Using(first: $0) } }
            .navigationTitle(card?.title ?? handout?.name ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .tabBar)
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    if handout != nil { NavigationLink("Edit", value: Spot.edit(id)) } else { Button("Edit") { reopen(side) } }
                    Menu("More", systemImage: "ellipsis") { more }
                        .confirmationDialog(card?.key == nil ? "Delete “\(card?.title ?? handout?.name ?? "")”? This can't be undone." : "Delete this card, here and online? Printed codes will stop working.", isPresented: $deleting, titleVisibility: .visible) {
                            Button("Delete", role: .destructive) { Task { await library.delete(id) } }
                        }
                }
            }
            .alert("Rename", isPresented: $renaming) {
                TextField("Name", text: $name)
                Button("Save") { rename() }
                Button("Cancel", role: .cancel) {}
            }
    }

    @ViewBuilder private var picture: some View {
        if let card {
            VStack(spacing: 20) {
                CardPicture(card: card, side: side, taped: true, long: 2400).padding(.horizontal, 30).padding(.vertical, 24).frame(maxWidth: .infinity, maxHeight: .infinity)
                if card.back != nil {
                    Picker("Side", selection: $side) { Text("Front").tag(Side.front); Text("Back").tag(Side.back) }.pickerStyle(.segmented).frame(maxWidth: 240)
                }
            }
            .padding(.bottom, 16)
        } else if let handout { if handout.isCard { GemWait() } else { HandoutSheet(handout: handout) } }
    }

    @ViewBuilder private var more: some View {
        Button("Full screen", systemImage: "arrow.up.left.and.arrow.down.right") { read() }
        FavoriteButton(page: library.page(id))
        Button("Rename", systemImage: "pencil") { name = handout?.title ?? card?.name ?? ""; renaming = true }
        if let handout { Button("Duplicate", systemImage: "plus.square.on.square") { let copy = library.duplicate(handout); open(.page(.handout(copy.id))) } }
        if let card, card.typed != true, card.back == nil {
            Menu("Add the back", systemImage: "rectangle.on.rectangle") {
                if Camera.ready { Button("Take a photo", systemImage: "camera") { camera = true } }
                Button("Choose a photo", systemImage: "photo") { choosing = true }
            }
        }
        Section { Button("Delete…", systemImage: "trash", role: .destructive) { deleting = true } }
    }

    #if DEBUG
    private var show: String { UserDefaults.standard.string(forKey: "show") ?? "" }
    private var first: UseView.Next? { show == "typedwidget" ? .widget : show == "pageprint" ? .print : UseView.Next(rawValue: show) }
    #endif

    private func rename() {
        name = name.trimmingCharacters(in: .whitespaces)
        if var h = handout { h.title = name; library.keep(h); if h.isCard { library.press(id) }; return }
        guard var card, card.name != name else { return }
        card.name = name
        library.keep(card)
    }

    private func reopen(_ side: Side) {
        guard let photo = UIImage(contentsOfFile: Shelf.photo(id, side).path) else { library.problem = "This card's photo couldn't be opened."; return }
        edit = Editing(side: side, photo: photo)
    }
}

/// A handout to read: the whole page, as it is sent.
struct HandoutSheet: View {
    @Environment(Library.self) private var library
    var handout: Handout
    @State private var image: UIImage?

    var body: some View {
        // its tile's picture stands in until the sharp one is drawn
        let shown = Drawn.now(handout, Drawn.sharp, library) ?? image ?? Drawn.now(handout, Drawn.small, library, old: true)
        ScrollView {
            if let image = shown {
                Image(uiImage: image).resizable().scaledToFit()
                    .clipShape(.rect(cornerRadius: 6)).shadow(color: .black.opacity(0.15), radius: 8, y: 3)
                    .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 24)
                    .accessibilityLabel(([handout.name] + handout.blocks.flatMap(\.said)).filter { !$0.isEmpty }.joined(separator: ". "))
            }
        }
        .overlay { if shown == nil { GemWait() } }
        .task(id: Drawn.Look(handout, library)) {
            // drawing holds up everything else, so it waits for the page to have opened
            if image == nil, Drawn.now(handout, Drawn.sharp, library) == nil { try? await Task.sleep(for: .milliseconds(450)) }
            if let made = await Drawn.picture(handout, Drawn.sharp, library) { image = made }
        }
    }
}

extension Library {
    /// Deletes what goes by this id, whichever kind it is.
    func delete(_ id: UUID) async { if let card = self[id] { await delete(card) } else if let h = handout(id) { delete(h) } }

    @discardableResult func duplicate(_ h: Handout) -> Handout {
        var copy = h.copied()
        copy.title = h.title.isEmpty ? "" : "\(h.title) copy"
        keep(copy)
        return copy
    }
}
