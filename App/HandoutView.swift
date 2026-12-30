import SwiftUI

/// Ready-made starting points, each shown as the page it makes.
struct TemplatesView: View {
    @Environment(\.dismiss) private var dismiss
    var pick: (Handout) -> Void
    @State private var pictures: [Template: UIImage] = [:]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    section("Worksheets", Template.toWrite)
                    section("To read and keep", Template.toRead)
                }
                .padding(20)
            }
            .background(Theme.paper)
            .navigationTitle("New handout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { Button("Blank page") { pick(Handout(blocks: [.blank(.words)])) } }
            }
        }
        .task {
            for t in Template.toWrite + Template.toRead where pictures[t] == nil {
                pictures[t] = Press.picture(t.handout, scale: 1.5)
                await Task.yield()
            }
        }
    }

    private func section(_ title: String, _ all: [Template]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            GridHeading(text: title)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 18)], spacing: 26) {
                ForEach(all) { t in
                    Button { pick(t.handout) } label: {
                        Tile(title: t.handout.title) { Color.white.overlay(alignment: .top) { if let p = pictures[t] { Image(uiImage: p).resizable().scaledToFit() } } }
                    }
                    .buttonStyle(Pressable())
                }
            }
        }
    }
}

/// A handout, typed straight onto the page it will be.
struct HandoutView: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    let id: UUID
    @State private var page: Handout?
    @State private var dress: Dress?
    @State private var dressing = false
    @State private var pickingCard = false
    @State private var sending = false

    var body: some View {
        Group {
            if let binding = Binding($page), let dress { sheetOfPaper(binding, dress) } else { Color.white }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Style", systemImage: "paintbrush") { dressing = true }
                Button("Share", systemImage: "square.and.arrow.up") { sending = true }
            }
            ToolbarItem(placement: .bottomBar) {
                Menu("Add", systemImage: "plus") {
                    ForEach(Block.Kind.allCases, id: \.self) { kind in Button(kind.rawValue, systemImage: kind.icon) { add(kind) }.disabled(kind == .card && library.cards.isEmpty) }
                }
                .menuOrder(.fixed)
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .sheet(isPresented: $dressing) { if let binding = Binding($page) { DressView(handout: binding) } }
        .sheet(isPresented: $sending) { if let page { SendView(pages: [.handout(page.id)], name: page.name) } }
        .sheet(isPresented: $pickingCard) {
            PickView(title: "Add a card", taken: [], cardsOnly: true) { picked in
                if case .card(let card) = picked { page?.blocks.append(Block(kind: .card, card: card)) }
                pickingCard = false
            }
        }
        .onAppear {
            guard page == nil else { return }
            page = library.handout(id)
            if page == nil { dismiss() }
            #if DEBUG
            dressing = UserDefaults.standard.string(forKey: "show") == "dress"
            #endif
        }
        .onChange(of: Look(page, library.trims), initial: true) { dress = page.map { Dress($0, on: .phone) } }
        // kept a moment after the typing stops, and before anything is sent
        .task(id: page) { try? await Task.sleep(for: .milliseconds(400)); if !Task.isCancelled { save() } }
        .onChange(of: sending) { save() }
        .onDisappear { save() }
    }

    private struct Look: Equatable {
        var letters: Handout.Letters?, large: Bool?, dress: UUID?, trims: Int
        init(_ h: Handout?, _ trims: Int) { letters = h?.letters; large = h?.large; dress = h?.dress; self.trims = trims }
    }

    private func sheetOfPaper(_ h: Binding<Handout>, _ dress: Dress) -> some View {
        List {
            PageTop(title: h.title, dress: dress, editing: true).plain()
            ForEach(h.blocks) { block in
                BlockView(block: block, dress: dress, editing: true)
                    .plain()
                    .overlay(alignment: .bottomTrailing) { if block.wrappedValue.kind.hasRows { rows(block) } }
                    .swipeActions { Button("Remove", systemImage: "trash", role: .destructive) { remove(block.wrappedValue) } }
                    .contextMenu {
                        Button("Duplicate", systemImage: "plus.square.on.square") { duplicate(block.wrappedValue) }
                        if block.wrappedValue.kind == .table { columns(block) }
                        Button("Remove", systemImage: "trash", role: .destructive) { remove(block.wrappedValue) }
                    }
            }
            .onMove { h.wrappedValue.blocks.move(fromOffsets: $0, toOffset: $1) }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(.white)
        // the page is paper: white, with dark words, by night too
        .environment(\.colorScheme, .light)
        .scrollDismissesKeyboard(.interactively)
        .animation(.snappy, value: h.wrappedValue.blocks.map(\.id))
    }

    private func rows(_ block: Binding<Block>) -> some View {
        Stepper("Rows", value: block.rows, in: 1...14).labelsHidden().scaleEffect(0.8, anchor: .bottomTrailing)
            .accessibilityLabel(block.wrappedValue.kind == .table ? "Rows" : "Lines").accessibilityValue("\(block.wrappedValue.rows)")
    }

    @ViewBuilder private func columns(_ block: Binding<Block>) -> some View {
        Button("Add a column", systemImage: "rectangle.split.3x1") { block.wrappedValue.items.append("") }.disabled(block.wrappedValue.items.count >= 5)
        Button("Remove the last column", systemImage: "rectangle") { block.wrappedValue.items.removeLast() }.disabled(block.wrappedValue.items.count <= 1)
    }

    private func add(_ kind: Block.Kind) { if kind == .card { pickingCard = true } else { page?.blocks.append(.blank(kind)) } }
    private func remove(_ block: Block) { page?.blocks.removeAll { $0.id == block.id } }
    private func duplicate(_ block: Block) {
        guard let i = page?.blocks.firstIndex(where: { $0.id == block.id }) else { return }
        var copy = block
        copy.id = UUID()
        page?.blocks.insert(copy, at: i + 1)
    }

    private func save() {
        guard let page, let old = library.handout(id) else { return }
        var same = page
        same.changed = old.changed
        if same != old { library.keep(page) }
    }
}

private extension View {
    func plain() -> some View {
        listRowSeparator(.hidden).listRowBackground(Color.white).listRowInsets(EdgeInsets(top: 10, leading: 24, bottom: 10, trailing: 24))
    }
}

/// Lettering, size, and the card a handout matches.
struct DressView: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @Binding var handout: Handout
    @AppStorage(Press.footKey) private var foot = ""

    var body: some View {
        NavigationStack {
            Form {
                if !library.cards.isEmpty {
                    Section("Match a card") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 14) {
                                choice(nil) { Image(systemName: "circle.slash").font(.title2).foregroundStyle(.secondary) }.accessibilityLabel("None")
                                ForEach(library.cards) { card in choice(card.id) { CardPicture(card: card, side: .front).padding(8) }.accessibilityLabel(card.title) }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
                Section {
                    Picker("Lettering", selection: $handout.letters) { ForEach(Handout.Letters.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                    Toggle("Large print", isOn: $handout.large)
                }
                Section { TextField("Your name or practice", text: $foot) } footer: { Text("Printed small at the foot of every handout.") }
            }
            .navigationTitle("Style")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", systemImage: "checkmark") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .presentationBackgroundInteraction(.enabled(upThrough: .medium))
    }

    private func choice(_ id: UUID?, @ViewBuilder _ picture: () -> some View) -> some View {
        Button { handout.dress = id } label: {
            picture().frame(width: 92, height: 72).background(Theme.paper, in: .rect(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(handout.dress == id ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: 3) }
        }
        .buttonStyle(Pressable())
        .accessibilityAddTraits(handout.dress == id ? .isSelected : [])
    }
}
