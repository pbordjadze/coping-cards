import PencilKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Starting points from every pack, by type of material, each shown as the page it makes.
struct TemplatesView: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    var pick: (Handout) -> Void
    /// The pack to choose from; nothing means all of them.
    @State private var from: String?

    private struct Source: Identifiable { var id: String; var name: String; var pages: [Handout] }
    private var packs: [Source] {
        var all = [Source(id: Template.pack, name: Template.pack, pages: Template.pages)]
        for p in library.packs {
            let pages = library.handouts(in: p.pages)
            if !pages.isEmpty { all.append(Source(id: p.id.uuidString, name: p.name, pages: pages)) }
        }
        return all
    }

    var body: some View {
        let packs = packs, shown = packs.filter { from == nil || $0.id == from }.flatMap(\.pages)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    if packs.count > 1 {
                        Picker("Pack", selection: $from) {
                            Text("All packs").tag(String?.none)
                            ForEach(packs) { Text($0.name).tag(String?.some($0.id)) }
                        }
                        .pickerStyle(.menu).buttonStyle(.glass)
                    }
                    if from == nil {
                        VStack(alignment: .leading, spacing: 16) {
                            GridHeading(text: "Start with a diagram")
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 14) { ForEach(Diagram.allCases) { d in Button { pick(Handout(title: "", blocks: [.diagram(d)])) } label: { DiagramTile(diagram: d) }.buttonStyle(Pressable()) } }
                                    .padding(.horizontal, 20).padding(.bottom, 12)
                            }
                            .padding(.horizontal, -20).scrollClipDisabled()
                        }
                    }
                    ByMaterial(handouts: shown) { h in Button { pick(h.copied()) } label: { HandoutTile(handout: h) }.buttonStyle(Pressable()) }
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
    @State private var choosing = false
    @State private var chosen: PhotosPickerItem?
    @State private var browsing = false
    @State private var drawing: Block?
    /// The piece last touched: the one Format styles, and what new ones are added after.
    @State private var touched: UUID?
    @State private var styling = false
    /// The page as it was, before each change, and what was undone.
    @State private var past: [Handout] = []
    @State private var undone: [Handout] = []
    @State private var last: Handout?

    var body: some View {
        sheets
            .photosPicker(isPresented: $choosing, selection: $chosen, matching: .images)
            .onChange(of: chosen) { _, item in
                guard let item else { return }
                chosen = nil
                Task { place(try? await item.loadTransferable(type: Data.self)) }
            }
            .fileImporter(isPresented: $browsing, allowedContentTypes: [.image]) { picked in
                guard case .success(let url) = picked else { return }
                let opened = url.startAccessingSecurityScopedResource()
                place(try? Data(contentsOf: url))
                if opened { url.stopAccessingSecurityScopedResource() }
            }
            // art dragged in from another app lands on the page
            .dropDestination(for: Data.self) { all, _ in
                let art = all.filter { UIImage(data: $0) != nil }
                art.forEach { place($0) }
                return !art.isEmpty
            }
            .fullScreenCover(item: $drawing) { block in
                DrawView(block: block.id) { made in
                    drawing = nil
                    guard made else { return }
                    if !FileManager.default.fileExists(atPath: Papers.picture(block.id).path) { page?.blocks.removeAll { $0.id == block.id }; return }
                    if page?.blocks.contains(where: { $0.id == block.id }) == false { insert(block) }
                    library.pictures += 1
                }
            }
            .onAppear {
                guard page == nil else { return }
                page = library.handout(id)
                last = page
                if page == nil { dismiss() }
                #if DEBUG
                let show = UserDefaults.standard.string(forKey: "show")
                dressing = show == "dress"
                if show == "piece" { touched = page?.blocks.first { $0.kind == .diagram }?.id; styling = touched != nil }
                #endif
            }
            .onChange(of: Look(page, library.trims), initial: true) { dress = page.map { Dress($0, on: .phone) } }
            // kept a moment after the typing stops, and before anything is sent
            .task(id: page) { try? await Task.sleep(for: .milliseconds(400)); if !Task.isCancelled { remember(); save() } }
            .onChange(of: sending) { save() }
            .onDisappear { save() }
    }

    private var sheets: some View {
        paper
            .sheet(isPresented: $dressing) { if let binding = Binding($page) { DressView(handout: binding) } }
            .sheet(isPresented: $styling) {
                if let block = piece, let dress { PieceView(block: block, dress: dress, duplicate: { duplicate(block.wrappedValue) }, remove: { remove(block.wrappedValue) }) }
            }
            .sheet(isPresented: $sending) { if let page { SendView(pages: [.handout(page.id)], name: page.name) } }
            .sheet(isPresented: $pickingCard) {
                PickView(title: "Add a card", taken: [], cardsOnly: true) { picked in
                    if case .card(let card) = picked { insert(Block(kind: .card, card: card)) }
                    pickingCard = false
                }
            }
    }

    private var paper: some View {
        Group {
            if let binding = Binding($page), let dress { sheetOfPaper(binding, dress) } else { Color.white }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Undo", systemImage: "arrow.uturn.backward") { remember(); step(&past, &undone) }.disabled(past.isEmpty)
                Button("Page style", systemImage: "paintbrush") { dressing = true }
                Button("Share", systemImage: "square.and.arrow.up") { sending = true }
                Menu("More", systemImage: "ellipsis") {
                    Button("Redo", systemImage: "arrow.uturn.forward") { remember(); step(&undone, &past) }.disabled(undone.isEmpty)
                    FavoriteButton(page: .handout(id))
                }
            }
            ToolbarItem(placement: .bottomBar) {
                Menu("Add", systemImage: "plus") {
                    Section { ForEach([Block.Kind.heading, .words, .bullets, .numbers, .checks], id: \.self, content: adder) }
                    Section {
                        ForEach([Block.Kind.lines, .blanks, .scale, .table], id: \.self, content: adder)
                        Menu("Diagram", systemImage: Block.Kind.diagram.icon) { ForEach(Diagram.allCases) { d in Button(d.rawValue) { insert(.diagram(d)) } } }
                    }
                    Section { ForEach([Block.Kind.divider, .space], id: \.self, content: adder) }
                    Section {
                        adder(.card).disabled(library.cards.isEmpty)
                        adder(.drawing)
                        Menu("Picture", systemImage: "photo") {
                            Button("From Photos", systemImage: "photo.on.rectangle") { choosing = true }
                            Button("From Files", systemImage: "folder") { browsing = true }
                        }
                    }
                }
                .menuOrder(.fixed)
            }
            ToolbarSpacer(.flexible, placement: .bottomBar)
            ToolbarItem(placement: .bottomBar) { format }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                format
            }
        }
        .toolbar(.hidden, for: .tabBar)
        // dark icons by night too, over the white page
        .toolbarColorScheme(.light, for: .navigationBar, .bottomBar)
    }

    private struct Look: Equatable {
        var page: Handout?, trims: Int
        /// The page without its words and pieces.
        init(_ h: Handout?, _ trims: Int) { page = h; page?.title = ""; page?.blocks = []; self.trims = trims }
    }

    private func sheetOfPaper(_ h: Binding<Handout>, _ dress: Dress) -> some View {
        List {
            PageTop(title: h.title, dress: dress, editing: true).plain()
            ForEach(h.blocks) { block in
                BlockView(block: block, dress: dress, editing: true)
                    .id(block.wrappedValue.kind.isPicture ? "\(block.wrappedValue.id) \(library.pictures)" : "\(block.wrappedValue.id)")
                    .overlay { if block.wrappedValue.kind == .drawing { Color.clear.contentShape(.rect).onTapGesture { drawing = block.wrappedValue }.accessibilityLabel("Draw on it again").accessibilityAddTraits(.isButton) } }
                    .plain()
                    .background { if touched == block.wrappedValue.id { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.accent.opacity(0.35), lineWidth: 1).padding(.horizontal, 14).padding(.vertical, 2) } }
                    .overlay(alignment: .bottomTrailing) { if block.wrappedValue.kind.hasRows, touched == block.wrappedValue.id { rows(block).transition(.opacity) } }
                    .contentShape(.rect)
                    .simultaneousGesture(TapGesture().onEnded { withAnimation(.snappy) { touched = block.wrappedValue.id } })
                    .swipeActions { Button("Remove", systemImage: "trash", role: .destructive) { remove(block.wrappedValue) } }
                    .contextMenu {
                        Button("Format", systemImage: "textformat") { touched = block.wrappedValue.id; styling = true }
                        Button("Duplicate", systemImage: "plus.square.on.square") { duplicate(block.wrappedValue) }
                        if block.wrappedValue.kind.hasRows {
                            Button(block.wrappedValue.kind == .table ? "Add a row" : "Add a line", systemImage: "plus") { block.wrappedValue.rows += 1 }.disabled(block.wrappedValue.rows >= 14)
                            Button(block.wrappedValue.kind == .table ? "Remove a row" : "Remove a line", systemImage: "minus") { block.wrappedValue.rows -= 1 }.disabled(block.wrappedValue.rows <= 1)
                        }
                        if block.wrappedValue.kind == .table { columns(block) }
                        if block.wrappedValue.kind.isPicture {
                            Picker("Size", selection: block.width) { Text("Small").tag(Block.Width.small); Text("Medium").tag(Block.Width.medium); Text("Large").tag(Block.Width.large) }
                        }
                        Button("Remove", systemImage: "trash", role: .destructive) { remove(block.wrappedValue) }
                    }
            }
            .onMove { h.wrappedValue.blocks.move(fromOffsets: $0, toOffset: $1) }
        }
        .listStyle(.plain)
        .contentMargins(.bottom, 72, for: .scrollContent)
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

    private func adder(_ kind: Block.Kind) -> some View { Button(kind.rawValue, systemImage: kind.icon) { add(kind) } }

    private func add(_ kind: Block.Kind) {
        switch kind {
        case .card: pickingCard = true
        case .drawing: drawing = .blank(.drawing)
        default: insert(.blank(kind))
        }
    }

    /// After the piece last touched, or at the end.
    private func insert(_ block: Block) {
        guard page != nil else { return }
        let i = page?.blocks.firstIndex { $0.id == touched }.map { $0 + 1 } ?? page?.blocks.count ?? 0
        page?.blocks.insert(block, at: i)
        touched = block.id
    }

    private var format: some View { Button("Format", systemImage: "textformat") { styling = true }.disabled(piece == nil) }

    /// The touched piece, found again each time: it may have moved or gone.
    private var piece: Binding<Block>? {
        guard let old = page?.blocks.first(where: { $0.id == touched }) else { return nil }
        return Binding { page?.blocks.first { $0.id == old.id } ?? old } set: { new in
            if let i = page?.blocks.firstIndex(where: { $0.id == old.id }) { page?.blocks[i] = new }
        }
    }

    /// Keeps the page as it was before the latest change.
    private func remember() {
        guard let page, let last, page != last else { return }
        past = (past + [last]).suffix(60)
        undone = []
        self.last = page
    }

    private func step(_ from: inout [Handout], _ to: inout [Handout]) {
        guard let back = from.popLast(), let now = page else { return }
        to.append(now)
        page = back
        last = back
    }

    /// Puts a picture on the page, no larger than a page can show.
    private func place(_ data: Data?) {
        guard let data, let image = UIImage(data: data) else { library.problem = "That picture couldn't be opened."; return }
        let block = Block.blank(.picture), k = min(1, 2200 / max(image.size.width * image.scale, image.size.height * image.scale))
        let size = CGSize(width: image.size.width * image.scale * k, height: image.size.height * image.scale * k), format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let small = UIGraphicsImageRenderer(size: size, format: format).pngData { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        do { try small.write(to: Papers.picture(block.id), options: .atomic) } catch { library.problem = "That picture couldn't be saved. \(error.localizedDescription)"; return }
        insert(block)
    }

    private func remove(_ block: Block) { page?.blocks.removeAll { $0.id == block.id } }
    private func duplicate(_ block: Block) {
        guard let i = page?.blocks.firstIndex(where: { $0.id == block.id }) else { return }
        var copy = block
        copy.id = UUID()
        Papers.copyPicture(block.id, copy.id)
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

/// Drawing with a finger or Apple Pencil, with the system's own tools.
struct DrawView: View {
    let block: UUID
    var done: (Bool) -> Void
    @State private var canvas = PKCanvasView()

    var body: some View {
        NavigationStack {
            DrawCanvas(canvas: canvas, strokes: Papers.strokes(block))
                .ignoresSafeArea(edges: .bottom)
                .background(.white)
                .navigationTitle("Draw")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel", systemImage: "xmark") { done(false) } }
                    ToolbarItemGroup(placement: .primaryAction) {
                        Button("Undo", systemImage: "arrow.uturn.backward") { canvas.undoManager?.undo() }
                        Button("Done", systemImage: "checkmark") { done(save()) }
                    }
                }
        }
    }

    /// Kept as a picture trimmed to its strokes, and as the strokes, to change later.
    private func save() -> Bool {
        let drawing = canvas.drawing, bounds = drawing.bounds.insetBy(dx: -6, dy: -6)
        if drawing.strokes.isEmpty { try? FileManager.default.removeItem(at: Papers.picture(block)); try? FileManager.default.removeItem(at: Papers.strokes(block)); return true }
        guard !bounds.isNull, !bounds.isEmpty else { return false }
        var image: UIImage?
        // always for white paper, whatever the phone's appearance
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent { image = drawing.image(from: bounds, scale: 3) }
        guard let png = image?.pngData(), (try? png.write(to: Papers.picture(block), options: .atomic)) != nil else { return false }
        try? drawing.dataRepresentation().write(to: Papers.strokes(block), options: .atomic)
        return true
    }
}

private struct DrawCanvas: UIViewRepresentable {
    let canvas: PKCanvasView
    let strokes: URL

    func makeUIView(context: Context) -> PKCanvasView {
        canvas.drawingPolicy = .anyInput
        canvas.overrideUserInterfaceStyle = .light
        canvas.backgroundColor = .white
        if let data = try? Data(contentsOf: strokes), let old = try? PKDrawing(data: data) { canvas.drawing = old }
        let tools = context.coordinator.tools
        tools.colorUserInterfaceStyle = .light
        tools.addObserver(canvas)
        tools.setVisible(true, forFirstResponder: canvas)
        Task { canvas.becomeFirstResponder() }
        return canvas
    }

    func updateUIView(_ view: PKCanvasView, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator() }
    final class Coordinator { let tools = PKToolPicker() }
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
                Section(library.cards.isEmpty ? "Tape" : "Tape, or match a card") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 14) {
                                choice(nil) { Image(systemName: "circle.slash").font(.title2).foregroundStyle(.secondary) }.accessibilityLabel("Plain")
                                ForEach(Tape.Pattern.allCases, id: \.self) { t in choice(nil, t) { Tape(t, seed: 3).frame(width: 66, height: 18).rotationEffect(.degrees(-4)) }.accessibilityLabel(t.name) }
                                ForEach(library.cards) { card in choice(card.id) { CardPicture(card: card, side: .front).padding(8) }.accessibilityLabel(card.title) }
                            }
                            .padding(.vertical, 4)
                        }
                }
                Section {
                    NavigationLink { FaceList(face: $handout.titleFace, same: "Same as the words") } label: { LabeledContent("Title and headings", value: handout.titleFace.map(Faces.name) ?? "Same as the words") }
                    NavigationLink { FaceList(face: $handout.text) } label: { LabeledContent("Words", value: handout.text.map(Faces.name) ?? "") }
                    Toggle("Large print", isOn: $handout.large)
                    Toggle("Center the title", isOn: $handout.centered.or(false))
                } header: { Text("Fonts") }
                Section("Color") { Swatches(color: $handout.color, own: handout.dress == nil ? handout.tape?.ink ?? Craft.blue : Craft.blue) }
                Section { TextField("Your name or practice", text: $foot) } footer: { Text("Printed small at the foot of every handout.") }
            }
            .navigationTitle("Page style")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", systemImage: "checkmark") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .presentationBackgroundInteraction(.enabled(upThrough: .medium))
    }

    private func choice(_ id: UUID?, _ tape: Tape.Pattern? = nil, @ViewBuilder _ picture: () -> some View) -> some View {
        let on = handout.dress == id && (id != nil || handout.tape == tape)
        return Button { handout.dress = id; if id == nil { handout.tape = tape } } label: {
            picture().frame(width: 92, height: 72).background(Theme.paper, in: .rect(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(on ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: 3) }
        }
        .buttonStyle(Pressable())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
