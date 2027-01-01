import PencilKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// A handout, typed straight onto the page it will be.
struct HandoutView: View {
    @Environment(Library.self) private var library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    let id: UUID
    /// Begun just now, over the app: it can be let go of whole.
    var new = false
    /// As it was when it opened.
    @State private var was: Handout?
    @State private var leaving = false
    /// A drawing on it was changed, which the page itself doesn't show.
    @State private var drew = false
    /// Done, and its picture is being drawn.
    @State private var finishing = false
    /// Where to scroll to and start typing: a piece just added, or the next blank.
    @State private var start: Start?
    /// The blank last typed in, and whether the keyboard is up.
    @State private var spot: Start?
    @State private var typing = false
    @State private var page: Handout?
    @State private var dress: Dress?
    @State private var dressing = false
    @State private var pickingCard = false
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
        kept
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
                    drew = true
                    if !FileManager.default.fileExists(atPath: Papers.picture(block.id).path) { page?.blocks.removeAll { $0.id == block.id }; return }
                    if page?.blocks.contains(where: { $0.id == block.id }) == false { insert(block) }
                    library.pictures += 1
                    // the same page as far as it knows, but its picture is out of date
                    if let page { library.keep(page) }
                }
            }
    }

    /// The page, kept as it changes.
    private var kept: some View {
        sheets
            .onAppear {
                library.editing = id
                guard page == nil else { return }
                page = library.handout(id)
                was = page
                last = page
                if page == nil { dismiss() }
                // a copy made to be written on starts at its first blank, once it has opened
                if new, page?.filling == true { Task { try? await Task.sleep(for: .milliseconds(700)); if let n = next { touched = n.block; start = n } } }
                #if DEBUG
                let show = UserDefaults.standard.string(forKey: "show")
                dressing = show == "dress" || show == "lookdress"
                if show == "fill" { Task { try? await Task.sleep(for: .seconds(1)); if let n = next { touched = n.block; start = n } } }
                if show == "piece" { touched = page?.blocks.first { $0.kind == .diagram }?.id; styling = touched != nil }
                #endif
            }
            .onChange(of: Seen(page, library.trims), initial: true) { dress = page.map { Dress($0, on: .phone) } }
            // made a card, or kept one, from elsewhere
            .onChange(of: library.handout(id)?.material) { _, now in if page?.material != now { page?.material = now } }
            // kept a moment after the typing stops, and before anything is sent
            .task(id: page) { try? await Task.sleep(for: .milliseconds(400)); if !Task.isCancelled { remember(); save() } }
            .onDisappear {
                save()
                if library.editing == id { library.editing = nil }
                drawItsCard()
            }
            // the app may not come back from here
            .onChange(of: phase) { _, now in if now != .active { save() }; if now == .background { drawItsCard() } }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in typing = true }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in typing = false }
            .onChange(of: styling || dressing) { _, up in if up { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) } }
    }

    private var sheets: some View {
        paper
            .sheet(isPresented: $dressing) { if let binding = Binding($page) { DressView(handout: binding) } }
            .sheet(isPresented: $styling) {
                if let block = piece, let dress { PieceView(block: block, dress: dress, duplicate: { duplicate(block.wrappedValue) }, remove: { remove(block.wrappedValue) }) }
            }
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
        // under the keyboard's round corners too
        .background { (dress?.ground ?? .white).ignoresSafeArea() }
        .navigationBarTitleDisplayMode(.inline)
        // Done is the one way out, and keeps everything
        .navigationBarBackButtonHidden()
        .toolbar {
            if new {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel", systemImage: "xmark") { if changed { leaving = true } else { letGo() } }
                        .confirmationDialog("Let go of this \(page?.isCard == true ? "card" : "handout")? What you changed isn't kept.", isPresented: $leaving, titleVisibility: .visible) { Button("Don't keep it", role: .destructive) { letGo() } }
                }
                ToolbarSpacer(.fixed, placement: .topBarLeading)
            }
            ToolbarItemGroup(placement: .topBarLeading) {
                Button("Undo", systemImage: "arrow.uturn.backward") { remember(); step(&past, &undone) }.disabled(past.isEmpty)
                Button("Redo", systemImage: "arrow.uturn.forward") { remember(); step(&undone, &past) }.disabled(undone.isEmpty)
            }
            ToolbarItem(placement: .confirmationAction) { Button("Done", systemImage: "checkmark") { finish() } }
        }
        .toolbar(.hidden, for: .tabBar)
        // dark icons by night too, over a white page
        .toolbarColorScheme(dark ? .dark : .light, for: .navigationBar)
        .foot { bar }
        .tint(dress?.look == nil ? Theme.accent : dress?.accent)
        .overlay { if finishing { MoonWait().padding(22).glassEffect(.regular, in: .rect(cornerRadius: Theme.corner)) } }
        .disabled(finishing)
    }

    /// At the foot of the page, and over the keyboard while typing. Its own, not the system's bar, whose glass goes by the
    /// phone's appearance and not the page's.
    private var bar: some View {
        HStack {
            Menu("Add", systemImage: "plus") {
                Section { ForEach([Block.Kind.heading, .words, .bullets, .numbers, .checks], id: \.self, content: adder) }
                Section {
                    ForEach([Block.Kind.lines, .blanks, .scale, .table], id: \.self, content: adder)
                    Menu("Diagram", systemImage: Block.Kind.diagram.icon) { ForEach(Diagram.allCases) { d in Button(d.rawValue) { insert(.diagram(d)) } } }
                }
                Section { ForEach([Block.Kind.divider, .space], id: \.self, content: adder) }
                Section {
                    adder(.card).disabled(library.scanned.isEmpty)
                    adder(.drawing)
                    Menu("Picture", systemImage: "photo") {
                        Button("From Photos", systemImage: "photo.on.rectangle") { choosing = true }
                        Button("From Files", systemImage: "folder") { browsing = true }
                    }
                }
            }
            .menuOrder(.fixed).buttonBorderShape(.circle).labelStyle(.iconOnly)
            Spacer()
            if typing, let next { Button("Next blank") { touched = next.block; start = next }.font(lettering) } else { Button("Page style") { dressing = true }.font(lettering) }
            Spacer()
            format.buttonBorderShape(.circle).labelStyle(.iconOnly)
        }
        .font(.headline)
        .buttonStyle(.glass).controlSize(.large)
        .padding(.horizontal, 20)
        .environment(\.colorScheme, dark ? .dark : .light)
    }

    /// The bar's words, written as the page's are.
    private var lettering: Font { dress?.look.map { Faces.grown($0.face, 18, .headline, .semibold) } ?? .headline }
    private var dark: Bool { dress?.look?.dark == true }

    private struct Seen: Equatable {
        var page: Handout?, trims: Int
        /// The page without its words and pieces.
        init(_ h: Handout?, _ trims: Int) { page = h; page?.title = ""; page?.blocks = []; self.trims = trims }
    }

    private func sheetOfPaper(_ h: Binding<Handout>, _ dress: Dress) -> some View {
        let turns = Dictionary(h.wrappedValue.blocks.enumerated().map { ($1.id, h.wrappedValue.turn($0)) }, uniquingKeysWith: { a, _ in a })
        return ScrollViewReader { to in List {
            if let look = dress.look { LookArt(look: look, wide: UIScreen.main.bounds.width, about: 0.34).listRowSeparator(.hidden).listRowBackground(dress.ground).listRowInsets(EdgeInsets()) }
            PageTop(title: h.title, dress: dress, editing: true).plain(dress)
            ForEach(h.blocks) { block in
                BlockView(block: block, dress: dress, editing: true, start: start?.block == block.wrappedValue.id ? start : nil, reached: { spot = Start(block: block.wrappedValue.id, blank: $0) }, place: turns[block.wrappedValue.id] ?? 0)
                    .id(place(of: block.wrappedValue))
                    .overlay { if block.wrappedValue.kind == .drawing { Color.clear.contentShape(.rect).onTapGesture { drawing = block.wrappedValue }.accessibilityLabel("Draw on it again").accessibilityAddTraits(.isButton) } }
                    .plain(dress)
                    .background { if touched == block.wrappedValue.id { RoundedRectangle(cornerRadius: 10).strokeBorder((dress.look == nil ? Craft.plum : dress.accent).opacity(0.35), lineWidth: 1).padding(.horizontal, -9).padding(.vertical, -5) } }
                    .overlay(alignment: .bottomTrailing) { if block.wrappedValue.kind.hasRows, touched == block.wrappedValue.id, !typing { rows(block).transition(.opacity) } }
                    .contentShape(.rect)
                    .simultaneousGesture(TapGesture().onEnded { withAnimation(.settle) { touched = block.wrappedValue.id } })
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
            if let look = dress.look { LookFoot(look: look, wide: UIScreen.main.bounds.width).listRowSeparator(.hidden).listRowBackground(Color.clear).listRowInsets(EdgeInsets()).accessibilityHidden(true) }
        }
        .listStyle(.plain)
        .contentMargins(.bottom, 24, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .background { if let look = dress.look { PagePaper(look: look).ignoresSafeArea() } else { dress.ground } }
        // the page is paper: as light or dark as it is, by day and by night
        .environment(\.colorScheme, dark ? .dark : .light)
        .scrollDismissesKeyboard(.interactively)
        .animation(.settle, value: h.wrappedValue.blocks.map(\.id))
        .task(id: start) {
            guard let start else { return }
            // a piece just added has to be on the page first
            try? await Task.sleep(for: start.wait / 2)
            if let b = page?.blocks.first(where: { $0.id == start.block }) { withAnimation(.settle) { to.scrollTo(place(of: b), anchor: .center) } }
            try? await Task.sleep(for: .milliseconds(900))
            if !Task.isCancelled { self.start = nil }
        }
        }
    }

    /// A picture's row is a new one when its picture is drawn again.
    private func place(of b: Block) -> String { b.kind.isPicture ? "\(b.id) \(library.pictures)" : "\(b.id)" }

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
        start = Start(block: block.id, wait: .milliseconds(350))
    }

    /// The blank after the one being typed in, or from the top again.
    private var next: Start? {
        guard let blocks = page?.blocks else { return nil }
        let here = blocks.firstIndex { $0.id == touched } ?? -1, blank = spot?.block == touched ? spot?.blank ?? -1 : -1
        let all = blocks.enumerated().flatMap { i, b in b.blanks.map { (i, $0) } }.filter { $0 != (here, blank) }
        return (all.first { $0 > (here, blank) } ?? all.first).map { Start(block: blocks[$0.0].id, blank: $0.1) }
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

    private var changed: Bool { drew || page.map { now in var old = was ?? now; old.changed = now.changed; return old != now } ?? false }
    /// Nothing on it, and nothing done to it.
    private var untouched: Bool { !changed && page?.title.isEmpty == true && page?.blocks.allSatisfy { $0.kind == .words && $0.text.isEmpty } == true }

    private func finish() {
        guard new else { save(); leave { dismiss() }; return }
        if untouched || (page?.filling == true && !changed) { letGo(); return }
        save()
        leave {
            // the library turns to it unseen, and this uncovers it
            library.show(.page(.handout(id)))
            dismiss()
        }
    }

    /// A card's picture is drawn before it is shown, so what is uncovered is what was typed.
    private func leave(_ go: @escaping () -> Void) {
        guard library.handout(id)?.isCard == true else { go(); return }
        finishing = true
        Task { await library.settle([.handout(id)]); go() }
    }

    private func letGo() {
        if let h = library.handout(id) { library.delete(h) }
        dismiss()
    }

    private func drawItsCard() { Task { await library.settle([.handout(id)]) } }

    private func save() {
        guard var page, let old = library.handout(id) else { return }
        page.blocks = page.blocks.map(\.tidied)
        var same = page
        same.changed = old.changed
        if same != old { library.keep(page) }
    }
}

private extension View {
    /// A piece on the page. A look's paper shows through from behind them all.
    func plain(_ dress: Dress) -> some View {
        listRowSeparator(.hidden).listRowBackground(dress.look == nil ? dress.ground : .clear).listRowInsets(EdgeInsets(top: 10, leading: 24, bottom: 10, trailing: 24))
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
    private var online: Bool { library[handout.id]?.key != nil }

    var body: some View {
        NavigationStack {
            Form { Group {
                Section("Look") {
                    LookRow(look: Binding { handout.style } set: { if $0 != handout.style { handout = handout.wearing($0) } }) {}
                        .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 0))
                }
                Section(library.scanned.isEmpty ? "Tape" : "Tape, or match a card") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 14) {
                                choice(nil) { Image(systemName: "circle.slash").font(.title2).foregroundStyle(.secondary) }.accessibilityLabel("Plain")
                                ForEach(Tape.Pattern.allCases, id: \.self) { t in choice(nil, t) { Tape(t, seed: 3).frame(width: 66, height: 18).rotationEffect(.degrees(-4)) }.accessibilityLabel(t.name) }
                                ForEach(library.scanned) { card in choice(card.id) { CardPicture(card: card, side: .front).padding(8) }.accessibilityLabel(card.title) }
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
                Section("Color") { Swatches(color: $handout.color, own: handout.dress == nil ? handout.style?.accent.color ?? handout.tape?.ink ?? Craft.plum : Craft.plum) }
                Section { Toggle("This is a card", isOn: Binding { handout.isCard } set: { handout.material = $0 ? .cards : nil }).disabled(online) } footer: { Text(online ? "Its printed QR code opens it as a card. Take it offline first to change this." : "A card can be a widget and a wallpaper, and has copies to print at the size of an index card.") }
                Section { TextField("Your name or practice", text: $foot) } footer: { Text("Printed small at the foot of every handout.") }
            }.listRowBackground(PageLook.row(handout.style)) }
            .wearing(handout.style)
            .navigationTitle("Page style")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", systemImage: "checkmark") { dismiss() } } }
        }
        .tint(handout.style?.accent.color ?? Theme.accent)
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
