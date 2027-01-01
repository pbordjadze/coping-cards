import CardKit
import SwiftUI

/// What a handout wears: its lettering, and what it borrowed from a card.
struct Dress {
    var face = Handout.Letters.serif.rawValue
    /// The font of its title and headings.
    var titleFace = Handout.Letters.serif.rawValue
    var bold: Bool?
    var italic = false
    var centered = false
    /// What its plain words are written in.
    var ink = Color.black
    /// The size of its plain text, in points.
    var size: CGFloat = 13
    var accent = Craft.plum
    var trim: UIImage?
    var tape: Tape.Pattern?
    var look: PageLook?
    /// The paper it is on.
    var ground = Color.white
    /// How tall a line to write on is, in letters; a printed page gives it what room it has.
    var room: CGFloat = 2.1
    var emblem: UIImage?
    /// The width of the page's words, in points, where it isn't the usual one.
    var wide: CGFloat?
    /// What its look draws with: its own colours, unless others were chosen.
    var dyes: Dyes?
    /// On a screen, where light can glow and paper can cast a shadow.
    var lit: Bool

    @MainActor init(_ h: Handout, on page: Medium) {
        lit = page == .phone
        face = h.text ?? face
        titleFace = h.titleFace ?? face
        centered = h.centered == true
        look = h.style
        if let look {
            // a page is printed on white, whatever the look's own paper, to spare the ink
            let print = page == .paper
            accent = (print ? look.printed : look.accent).color
            ink = print && look.dark ? .black : look.words.color
            ground = print ? .white : look.ground.color
            dyes = look.dyes(printed: print)
        }
        let usual = accent
        defer {
            if let own = h.color { accent = own.color }
            if accent != usual { dyes?.take(Tint(accent)) }
        }
        size = (page == .paper ? 13 : 17) * (h.large ? 1.35 : 1)
        guard let id = h.dress else {
            tape = h.tape
            if let tape { accent = tape.ink }
            return
        }
        trim = Shown.read(Shelf.trim(id), long: 1600)
        // on a card there's no room for a card
        if !h.isCard { emblem = Shown.read(Shelf.clean(id, .front), long: 700) }
        if let data = try? Data(contentsOf: Shelf.accent(id)), let c = try? JSONDecoder().decode(Tint.self, from: data) { accent = c.color }
    }

    /// What one piece of the page wears: the page's own, and whatever was chosen for it.
    func on(_ b: Block) -> Dress {
        var d = self
        d.face = b.face ?? (b.kind == .heading ? titleFace : face)
        d.size = size * CGFloat(min(max(b.size ?? 1, 0.5), 3))
        d.bold = b.bold
        d.italic = b.italic == true
        if let c = b.color { d.accent = c.color; d.dyes?.take(c); if b.kind == .words { d.ink = c.color } }
        return d
    }

    /// What a title or a heading is written in where it stands on a solid piece of its look's colour.
    func on(title: Bool, _ place: Int = 0) -> Color? {
        guard let look, look.solid, let dyes else { return nil }
        return dyes.on(look.behind(title: title, place, dyes)).color
    }

    @MainActor func font(_ k: CGFloat = 1, _ weight: Font.Weight = .regular) -> Font { Faces.font(face, size * k, bold.map { $0 ? .bold : .regular } ?? weight, italic: italic) }
}

/// Where a page is read: on paper, or on a phone, where a wide table can't be.
enum Medium { case paper, phone }

/// Words on a page, typed in place when the page is being made.
struct Words: View {
    @Binding var text: String
    var hint: String
    var editing: Bool
    var side = Alignment.leading
    /// Its colour, where it isn't on the page's own paper.
    var on: Color?
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        if editing {
            TextField(hint, text: $text, prompt: Text(hint).foregroundStyle(on?.opacity(0.7) ?? (scheme == .dark ? Color.white : .black).opacity(0.4)), axis: .vertical).fixedSize(horizontal: false, vertical: true)
        } else { Text(text).frame(maxWidth: .infinity, alignment: side).fixedSize(horizontal: false, vertical: true) }
    }
}

/// The top of a handout.
struct PageTop: View {
    @Binding var title: String
    var dress: Dress
    var editing = false
    /// The heaviest letters are set a little smaller, since they are also the widest.
    private var tall: CGFloat { dress.size * (dress.look == .cut ? 1.6 : 2) }
    var body: some View {
        VStack(alignment: dress.centered ? .center : .leading, spacing: dress.size) {
            if let trim = dress.trim { Image(uiImage: trim).resizable().scaledToFit().accessibilityHidden(true) }
            if let tape = dress.tape { Tape(tape, seed: 3).frame(width: dress.size * 9, height: dress.size * 1.7).rotationEffect(.degrees(-1.6)).padding(.vertical, 2) }
            HStack(alignment: .center, spacing: dress.size) {
                Words(text: $title, hint: "Title", editing: editing, side: dress.centered ? .center : .leading, on: dress.on(title: true))
                    .multilineTextAlignment(dress.centered ? .center : .leading).font(Faces.font(dress.titleFace, tall, dress.look?.titleWeight ?? .bold)).foregroundStyle(dress.on(title: true) ?? dress.accent)
                    .shadow(color: dress.lit && dress.look == .glow ? dress.accent.opacity(0.75) : .clear, radius: dress.size * 0.5)
                    .modifier(Headed(text: title.isEmpty ? "Title" : title, font: (dress.titleFace, tall, dress.look?.titleWeight ?? .bold), title: true, dress: dress))
                    .accessibilityAddTraits(.isHeader)
                if let emblem = dress.emblem { Image(uiImage: emblem).resizable().scaledToFit().clipShape(.rect(cornerRadius: 3)).frame(width: dress.size * 7, height: dress.size * 6).rotationEffect(.degrees(2)).accessibilityHidden(true) }
            }
        }
        .foregroundStyle(dress.ink)
    }
}

/// What a look puts behind its titles and headings, and the room that takes. Plain pages have neither.
private struct Headed: ViewModifier {
    var text: String
    var font: (face: String, size: CGFloat, weight: Font.Weight)
    var title = false
    var place = 0
    var mid = true
    var dress: Dress

    func body(content: Content) -> some View {
        if let look = dress.look, let dyes = dress.dyes {
            let s = dress.size, around = room(look, s), long = Faces.wide(text, font.face, font.size, font.weight) + around.leading + 3
            content.padding(around)
                .background { Inked { z in
                    // rules either side of a heading are for one in the middle
                    look == .engraved && !title && !mid ? look.heading(z, title: false, long: z.width, place, dyes) : look.heading(z, title: title, long: long, place, dyes)
                } }
        } else { content }
    }

    private func room(_ look: PageLook, _ s: CGFloat) -> EdgeInsets {
        switch look {
        case .cut: EdgeInsets(top: s * 0.4, leading: s * 0.7, bottom: s * 0.4, trailing: s * 1.3)
        // the title's shapes stand at its end
        case .poster: EdgeInsets(top: s * (title ? 0.6 : 0.35), leading: s * 0.7, bottom: s * (title ? 0.6 : 0.35), trailing: title ? 74 : s * 2.4)
        case .ink: EdgeInsets(top: 0, leading: 0, bottom: s * (title ? 0.75 : 0.35), trailing: 0)
        case .glow: EdgeInsets(top: 0, leading: 0, bottom: s * (title ? 0.6 : 0.4), trailing: 0)
        case .pencil: EdgeInsets(top: 0, leading: 0, bottom: s * (title ? 0.7 : 0.1), trailing: 0)
        case .minarets: EdgeInsets(top: 0, leading: 0, bottom: s * (title ? 1 : 0.35), trailing: 0)
        case .engraved: EdgeInsets(top: title ? s * 0.65 : 0, leading: 0, bottom: title ? s * 0.65 : s * 0.15, trailing: 0)
        }
    }
}

/// A place on a page for the typing to start: in a piece, or in one of its blanks.
struct Start: Equatable {
    var block: UUID
    var blank: Int?
    /// How long a menu takes to get out of the way.
    var wait = Duration.zero
}

/// One block as it looks on the page. The same view is typed into, printed and sent.
struct BlockView: View {
    @Binding var block: Block
    var dress: Dress
    var medium = Medium.phone
    var editing = false
    /// Where the typing should start, when it should start here.
    var start: Start?
    /// Told which of its blanks is being written in.
    var reached: (Int) -> Void = { _ in }
    /// Its turn among the page's pieces, for the looks that change colour as they go.
    var place = 0

    var body: some View {
        let worn = dress.on(block), frame = block.frame ?? .bare, pad = frame == .bare ? 0 : dress.size * 0.9
        BlockBody(block: $block, dress: worn, medium: medium, editing: editing, start: start, reached: reached, place: place, inset: pad)
            .padding(pad)
            .background { if frame == .tint || frame == .tape { RoundedRectangle(cornerRadius: frame == .tape ? 3 : 10).fill(worn.accent.opacity(0.1)) } }
            .overlay { if frame == .line { if let look = worn.look, let dyes = worn.dyes { Inked { look.border($0, dyes) } } else { RoundedRectangle(cornerRadius: 10).strokeBorder(worn.accent, lineWidth: 1.2) } } }
            .overlay(alignment: .top) { if frame == .tape { Tape(dress.tape ?? .moonlight, seed: 4).frame(width: dress.size * 6, height: dress.size * 1.2).rotationEffect(.degrees(-2)).offset(y: -dress.size * 0.6) } }
            .padding(.top, frame == .tape ? dress.size * 0.6 : 0)
    }
}

/// What is in the block, without what is behind it.
private struct BlockBody: View {
    @Binding var block: Block
    var dress: Dress
    var medium: Medium
    var editing: Bool
    var start: Start?
    var reached: (Int) -> Void
    var place: Int
    /// What the frame around it takes from each side.
    var inset: CGFloat
    @FocusState private var item: Int?
    @FocusState private var typing: Bool

    // rules are a whole point: thinner ones are rounded away on some lines of a printed page
    private var pale: Color { dress.ink.opacity(0.3) }

    var body: some View {
        Group {
            switch block.kind {
            case .heading:
                let on = dress.on(title: false, place), weight = dress.bold.map { $0 ? Font.Weight.bold : .regular } ?? .semibold
                words("Heading", on: on).font(dress.font(1.3, .semibold)).foregroundStyle(on ?? dress.accent)
                    .modifier(Headed(text: block.text.isEmpty ? "Heading" : block.text, font: (dress.face, dress.size * 1.3, weight), place: place, mid: side == .center, dress: dress))
                    .accessibilityAddTraits(.isHeader)
            case .words: words(block.hint ?? "Text").font(dress.font()).lineSpacing(dress.size * 0.25)
            case .bullets, .numbers, .checks: list
            case .lines:
                VStack(alignment: .leading, spacing: 0) {
                    question
                    ruled
                }
            case .scale: scale
            case .table: if medium == .phone, !editing, block.items.count > 4, block.names.allSatisfy(\.isEmpty), block.answers == nil { boxes } else { table }
            case .blanks: blanks
            case .diagram:
                VStack(alignment: .leading, spacing: dress.size) {
                    if editing || !block.text.isEmpty { words("Title, if it needs one").font(dress.font(1, .semibold)) }
                    DiagramView(block: $block, dress: dress, wide: wide, editing: editing).frame(maxWidth: .infinity)
                }
            case .divider: divider
            case .space: Color.clear.frame(height: dress.size * 1.5 * CGFloat(max(1, block.rows)))
                .overlay { if editing { RoundedRectangle(cornerRadius: 6).strokeBorder(dress.ink.opacity(0.2), style: StrokeStyle(lineWidth: 1, dash: [4, 4])) } }.accessibilityLabel("Space")
            case .card, .picture, .drawing:
                if let picture = (block.kind == .card ? block.card.map { Shelf.clean($0, .front) } : Papers.picture(block.id)).flatMap({ Shown.read($0, long: medium == .paper ? 2600 : 1400) }) {
                    // the space it is given is measured by a shape, since a printed page has no screen to measure
                    let shape = picture.size.width / max(1, picture.size.height)
                    let wide = min(self.wide * block.width.rawValue, (medium == .paper ? 420 : 460) * shape)
                    Image(uiImage: picture).resizable().frame(width: wide, height: wide / shape).clipShape(.rect(cornerRadius: block.kind == .card ? 6 : 0))
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(block.kind == .drawing ? "Drawing" : "Picture")
                }
            }
        }
        .foregroundStyle(dress.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: start) {
            guard let start, editing else { return }
            try? await Task.sleep(for: start.wait)
            if Task.isCancelled { return }
            switch block.kind {
            case .heading, .words: typing = true
            case .lines: if let n = start.blank { item = n } else { typing = true }
            case .bullets, .numbers, .checks: item = start.blank ?? 0
            case .table, .blanks: if let n = start.blank { item = n }
            default: break
            }
        }
        .onChange(of: item) { _, now in if let now { reached(now) } }
    }

    /// The width there is to draw in, in points.
    private var wide: CGFloat { (dress.wide ?? (medium == .paper ? Press.paper.width - 108 : editing ? min(342, UIScreen.main.bounds.width - 48) : 342)) - 2 * inset }

    private var side: Block.Align { block.align ?? (dress.look == .engraved && block.kind == .heading ? .center : .left) }

    private func words(_ hint: String, on: Color? = nil) -> some View {
        Words(text: $block.text, hint: hint, editing: editing, side: side == .left ? .leading : side == .center ? .center : .trailing, on: on)
            .multilineTextAlignment(side == .left ? .leading : side == .center ? .center : .trailing)
            .focused($typing)
    }

    /// Labels, each with a line to write on after it.
    private var blanks: some View {
        HStack(alignment: .bottom, spacing: dress.size) {
            ForEach(block.items.indices, id: \.self) { i in
                HStack(alignment: .bottom, spacing: dress.size * 0.5) {
                    Words(text: at(i), hint: "Label", editing: editing).font(dress.font(1, .semibold)).fixedSize(horizontal: true, vertical: false)
                    if editing || !block[answer: i].isEmpty {
                        Words(text: answer(i), hint: "", editing: editing).font(dress.font()).focused($item, equals: i).frame(maxWidth: .infinity).overlay(alignment: .bottom) { rule(i) }.layoutPriority(-1).accessibilityLabel(block.items[i])
                    } else { rule(i).frame(maxWidth: .infinity).layoutPriority(-1) }
                }
            }
        }
        .padding(.top, dress.size * 0.6)
    }

    @ViewBuilder private var divider: some View {
        switch block.mark ?? .line {
        case .line: rule(0, Rectangle().fill(dress.accent.opacity(0.6))).frame(height: 1.5).padding(.vertical, dress.size * 0.4)
        case .dots: HStack(spacing: dress.size) { ForEach(0..<3, id: \.self) { _ in Circle().fill(dress.accent).frame(width: dress.size * 0.45, height: dress.size * 0.45) } }.frame(maxWidth: .infinity).padding(.vertical, dress.size * 0.3)
        case .tape: Tape(dress.tape ?? .moonlight, seed: 6).frame(height: dress.size * 1.1).padding(.vertical, 2)
        }
    }
    private func rule(_ i: Int) -> some View { rule(i, Rectangle().fill(pale)).frame(height: 1) }
    /// A line as its look draws one, or else this.
    @ViewBuilder private func rule(_ i: Int, _ plain: some View) -> some View {
        if let look = dress.look, let dyes = dress.dyes { let s = dress.size; Inked { z in look.rule(z.width, s, place + i, dyes) } } else { plain }
    }
    @ViewBuilder private var question: some View {
        if editing || !block.text.isEmpty { words("What to ask").font(dress.font(1, .semibold)) }
    }

    /// Lines to write on. What is typed sits on them, one line to each, and more come when it runs over.
    private var ruled: some View {
        let pitch = dress.size * dress.room, above = max(0, pitch - Faces.advance(dress.face, dress.size, bold: dress.bold == true, italic: dress.italic))
        return Group {
            if editing || !block[answer: 0].isEmpty {
                Words(text: answer(0), hint: "Write here", editing: editing).font(dress.font()).lineSpacing(above).focused($item, equals: 0).accessibilityLabel(block.text.isEmpty ? "Lines to write on" : block.text)
            } else { Color.clear.frame(height: 1) }
        }
        .padding(.top, above)
        // down onto the rule, its tails below it
        .offset(y: dress.size * 0.14)
        .frame(maxWidth: .infinity, minHeight: pitch * CGFloat(max(1, block.rows)), alignment: .topLeading)
        .background {
            if let look = dress.look, let dyes = dress.dyes {
                let s = dress.size
                GeometryReader { g in
                    ForEach(0..<max(1, Int((g.size.height + 2) / pitch)), id: \.self) { i in Inked { z in look.rule(z.width, s, place + i, dyes) }.frame(height: 1).offset(y: CGFloat(i + 1) * pitch - 1) }
                }
            } else { Rules(pitch: pitch).fill(pale) }
        }
        .contentShape(.rect)
        .onTapGesture { if editing { item = 0 } }
    }

    private func answer(_ i: Int) -> Binding<String> { Binding { block[answer: i] } set: { block[answer: i] = $0 } }

    /// An item by its place, safe while the list is changing under it.
    private func at(_ i: Int) -> Binding<String> {
        Binding { i < block.items.count ? block.items[i] : "" } set: { if i < block.items.count { block.items[i] = $0 } }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: dress.size * 0.6) {
            ForEach(block.items.indices, id: \.self) { i in
                if editing || block.kind == .checks || !block.items[i].isEmpty {
                    HStack(alignment: .top, spacing: dress.size * 0.7) {
                        // each mark is centred on a line of its own: an empty field has no baseline to sit on
                        if block.kind == .checks {
                            if let look = dress.look, let dyes = dress.dyes { line(Inked { z in look.box(z.width, place + i, dyes) }.frame(width: dress.size, height: dress.size)) } else {
                                line(RoundedRectangle(cornerRadius: 3).stroke(dress.accent, lineWidth: 1.2).frame(width: dress.size, height: dress.size))
                            }
                        } else if block.kind == .numbers {
                            Text("\(i + 1).").font(dress.font(1, .semibold)).foregroundStyle(dress.accent).monospacedDigit()
                        } else {
                            line(bullet(i))
                        }
                        if !editing, block.items[i].isEmpty { Text(" ").font(dress.font()).frame(maxWidth: .infinity).overlay(alignment: .bottom) { rule(i) } } else {
                            Words(text: at(i), hint: block.kind == .checks ? "Write here" : "Item", editing: editing).font(dress.font()).focused($item, equals: i)
                                .overlay(alignment: .bottom) { if block.kind == .checks, at(i).wrappedValue.isEmpty { rule(i) } }
                                .onChange(of: at(i).wrappedValue) { _, new in split(i, new) }
                        }
                    }
                }
            }
        }
        .onChange(of: item) { _, now in
            // items left empty go when the list is left, but a checklist may keep blanks to fill in
            if now == nil, block.kind != .checks, block.items.contains(where: { !$0.isEmpty }) { block.items.removeAll { $0.isEmpty } }
        }
    }

    @ViewBuilder private func bullet(_ i: Int) -> some View {
        let s = dress.size
        if let look = dress.look { Path { p in p.addLines(look.bullet.map { CGPoint(x: $0.x * s * 0.8, y: $0.y * s * 0.8) }); p.closeSubpath() }.fill(dress.dyes?.turn(i).color ?? dress.accent).frame(width: s * 0.8, height: s * 0.8) } else {
            Sparkle(pinch: 0.3).fill(dress.accent).frame(width: s * 0.72, height: s * 0.72)
        }
    }

    /// A mark in the middle of one line of the words beside it.
    private func line(_ mark: some View) -> some View { Text(" ").font(dress.font()).frame(width: dress.size).overlay { mark }.accessibilityHidden(true) }

    /// Return goes on to the next item if it is waiting to be filled in, or else makes one, and a pasted list becomes one.
    private func split(_ i: Int, _ new: String) {
        guard new.contains("\n"), i < block.items.count else { return }
        let parts = new.components(separatedBy: "\n")
        if parts.count == 2, parts.allSatisfy(\.isEmpty) { block.items[i] = ""; item = nil; return }
        if parts.count == 2, parts[1].isEmpty, i + 1 < block.items.count, block.items[i + 1].isEmpty { block.items[i] = parts[0]; item = i + 1; return }
        block.items.replaceSubrange(i...i, with: parts)
        Task { item = i + parts.count - 1 }
    }

    private var scale: some View {
        VStack(alignment: .leading, spacing: dress.size * 0.6) {
            question
            HStack(spacing: 0) {
                let d = medium == .paper ? dress.size * 2.1 : 27
                ForEach(0..<11, id: \.self) { n in
                    if n > 0 { Spacer(minLength: 1) }
                    let on = block[answer: 0] == "\(n)"
                    Text("\(n)").font(dress.font(medium == .paper ? 0.9 : 0.75, .medium)).minimumScaleFactor(0.5).lineLimit(1).padding(3)
                        .foregroundStyle(dress.look.flatMap { l in dress.dyes.map { l.number(n, on: on, $0).color } } ?? (on ? dress.ground : dress.ink))
                        .frame(width: d, height: d)
                        .background { if let look = dress.look, let dyes = dress.dyes { Inked { z in look.notch(z.width, n, on: on, dyes) } } else if on { Circle().fill(dress.accent) } }
                        .overlay { if dress.look == nil { Circle().strokeBorder(dress.accent, lineWidth: 1) } }
                        .contentShape(Rectangle().inset(by: -7))
                        .onTapGesture { if editing { block[answer: 0] = on ? "" : "\(n)" } }
                }
            }
            .accessibilityElement(children: .ignore).accessibilityLabel("0 to 10").accessibilityValue(block[answer: 0])
            .accessibilityAdjustableAction { way in
                guard editing else { return }
                let now = Int(block[answer: 0]) ?? 5
                block[answer: 0] = "\(min(10, max(0, way == .increment ? now + 1 : now - 1)))"
            }
            HStack(alignment: .top) {
                Words(text: at(0), hint: "Low end", editing: editing)
                Words(text: at(1), hint: "High end", editing: editing, side: .trailing).multilineTextAlignment(.trailing)
            }
            .font(dress.font(0.85)).foregroundStyle(dress.ink.opacity(0.65))
        }
    }

    /// What a row is called, in its first box.
    private func name(_ row: Int) -> Binding<String> {
        Binding { row < block.names.count ? block.names[row] : "" } set: { new in
            while block.names.count <= row { block.names.append("") }
            block.names[row] = new
        }
    }
    private var small: Bool { medium == .phone && block.items.count > 2 }

    /// Even columns, unless the rows are named: then a column is as wide as its heading suggests.
    private var weights: [CGFloat] { block.items.map { block.names.isEmpty || block.items.count < 3 ? 1 : CGFloat(max(4, $0.count)).squareRoot() } }

    private var table: some View {
        VStack(spacing: 0) {
            ForEach(0...max(1, block.rows), id: \.self) { row in
                Columns(weights: weights) {
                    ForEach(block.items.indices, id: \.self) { i in
                        Group {
                            if row == 0 { Words(text: at(i), hint: "Heading", editing: editing, on: dress.on(title: true)).foregroundStyle(dress.on(title: true) ?? dress.ink).font(dress.font(small ? 0.72 : 0.95, .semibold)).padding(dress.size * (small ? 0.4 : 0.6)) } else if i == 0 {
                                Words(text: name(row - 1), hint: "", editing: editing).focused($item, equals: (row - 1) * Block.across).font(dress.font(small ? 0.72 : 0.95)).padding(.horizontal, dress.size * (small ? 0.4 : 0.6)).frame(minHeight: dress.size * (dress.room + 0.7))
                            } else {
                                let n = (row - 1) * Block.across + i
                                if editing || !block[answer: n].isEmpty {
                                    Words(text: answer(n), hint: "", editing: editing).font(dress.font(small ? 0.72 : 0.95)).focused($item, equals: n).padding(.horizontal, dress.size * (small ? 0.4 : 0.6)).padding(.vertical, 4).frame(minHeight: dress.size * (dress.room + 0.7))
                                        .accessibilityLabel([block.items[i], name(row - 1).wrappedValue].filter { !$0.isEmpty }.joined(separator: ", "))
                                } else { Color.clear.frame(height: dress.size * (dress.room + 0.7)) }
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                        .contentShape(.rect)
                        .onTapGesture { if editing, row > 0 { item = (row - 1) * Block.across + i } }
                        .overlay(alignment: .leading) { if i > 0, dress.look != .ink { Rectangle().fill(pale).frame(width: 1) } }
                    }
                }
                .background(row == 0 ? dress.accent.opacity(dress.look?.solid == true ? 1 : 0.1) : .clear)
                if row < max(1, block.rows) { rule(row) }
            }
        }
        .clipShape(.rect(cornerRadius: dress.look == nil ? 8 : 0))
        .overlay { frame }
    }

    /// The edge of a table, or of a box to write in.
    @ViewBuilder private var frame: some View {
        if let look = dress.look, let dyes = dress.dyes { Inked { look.border($0, dyes) } } else { RoundedRectangle(cornerRadius: 8).stroke(pale, lineWidth: 0.75) }
    }

    /// A wide table on a narrow phone: one box under each heading.
    private var boxes: some View {
        VStack(alignment: .leading, spacing: dress.size) {
            ForEach(block.items.indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: dress.size * 0.4) {
                    Words(text: at(i), hint: "Heading", editing: editing).font(dress.font(0.95, .semibold))
                    frame.frame(height: dress.size * 1.5 * CGFloat(max(2, block.rows)))
                }
            }
        }
    }
}

/// Ruled lines, each at the foot of its row.
private struct Rules: Shape {
    var pitch: CGFloat
    func path(in r: CGRect) -> Path {
        Path { p in
            guard pitch > 1 else { return }
            for i in 1...max(1, Int((r.height + 2) / pitch)) { p.addRect(CGRect(x: r.minX, y: r.minY + CGFloat(i) * pitch - 1, width: r.width, height: 1)) }
        }
    }
}

/// A table's row: cells side by side, each its share of the width, all as tall as the tallest.
private struct Columns: Layout {
    var weights: [CGFloat]
    private func widths(_ all: CGFloat, _ n: Int) -> [CGFloat] {
        let w = (0..<n).map { $0 < weights.count ? weights[$0] : 1 }, sum = max(w.reduce(0, +), 0.01)
        return w.map { all * $0 / sum }
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let all = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 342, height: 0)).width, w = widths(all, subviews.count)
        return CGSize(width: all, height: subviews.indices.map { subviews[$0].sizeThatFits(ProposedViewSize(width: w[$0], height: nil)).height }.max() ?? 0)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (i, w) in widths(bounds.width, subviews.count).enumerated() {
            subviews[i].place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: w, height: bounds.height))
            x += w
        }
    }
}

/// Handouts as files: a printable PDF, and one tall picture that reads well on a phone.
@MainActor enum Press {
    static var paper: CGSize { Locale.current.measurementSystem == .us || Locale.current.region == "CA" ? CGSize(width: 612, height: 792) : CGSize(width: 595, height: 842) }
    private static let margin: CGFloat = 54
    static let footKey = "foot"

    private struct Part { var block: Block?; var view: AnyView }

    private static func parts(_ h: Handout, _ dress: Dress, _ medium: Medium) -> [Part] {
        var out = [Part(block: nil, view: AnyView(PageTop(title: .constant(h.title), dress: dress)))]
        for (i, b) in h.blocks.enumerated() {
            let place = h.turn(i)
            if b.kind == .words || b.kind == .heading, b.text.isEmpty {
                // a prompt left unanswered becomes lines to answer it on
                if b.hint != nil { out.append(Part(block: b, view: AnyView(BlockView(block: .constant(Block(kind: .lines, rows: 2)), dress: dress, medium: medium, place: place)))) }
                continue
            }
            // a long text may run over the page between its paragraphs
            let texts = b.kind == .words ? b.text.components(separatedBy: "\n").filter { !$0.isEmpty } : [b.text]
            for t in texts {
                var c = b
                c.text = t
                out.append(Part(block: c, view: AnyView(BlockView(block: .constant(c), dress: dress, medium: medium, place: place))))
            }
        }
        return out
    }

    /// A handout's parts, top to bottom, as a phone or a card shows them.
    static func pieces(_ h: Handout, _ dress: Dress) -> [AnyView] { parts(h, dress, .phone).map(\.view) }

    /// Draws a handout's pages into a PDF.
    static func print(_ h: Handout, into c: CGContext) {
        var dress = Dress(h, on: .paper)
        let page = paper, wide = page.width - 2 * margin
        let foot = UserDefaults.standard.string(forKey: footKey) ?? ""
        let bottom = page.height - margin - 18
        // a look's art lies across the top of the first page, lower where the page is full
        var about: CGFloat = 0.24
        var top: CGFloat { dress.look.map { LookArt.tall($0, page.width, about) + 22 } ?? margin }
        var y = margin, number = 0
        func open() {
            c.beginPDFPage(nil)
            number += 1
            y = margin
            if let look = dress.look, let dyes = dress.dyes {
                let over = number == 1 ? LookArt.tall(look, page.width, about) : 0, foot = LookFoot(look: look, wide: page.width, printed: true)
                draw(Inked(spill: 0) { look.edge($0, from: over, dyes) }.frame(width: page.width, height: page.height), at: 0, c, left: 0)
                c.saveGState()
                ImageRenderer(content: foot).render { _, paint in paint(c) }
                c.restoreGState()
            }
            if number == 1, let look = dress.look {
                y = top
                draw(LookArt(look: look, wide: page.width, about: about, paper: look.dark ? nil : Tint(1, 1, 1)), at: 0, c, left: 0)
            }
            let line = [foot, number > 1 ? "\(h.name), page \(number)" : ""].filter { !$0.isEmpty }.joined(separator: "   ")
            if !line.isEmpty { draw(Text(line).font(dress.font(0.75)).foregroundStyle(.black.opacity(0.6)).frame(width: wide, alignment: .leading), at: page.height - margin + 4, c) }
        }
        func lay() -> (all: [(block: Block?, drawn: ImageRenderer<AnyView>)], sizes: [CGSize], tall: CGFloat) {
            let all = parts(h, dress, .paper).map { p in (block: p.block, drawn: ImageRenderer(content: AnyView(p.view.frame(width: wide)))) }
            let sizes = all.map { size($0.drawn) }
            return (all, sizes, sizes.indices.reduce(0) { $0 + sizes[$1].height + ($1 == 0 ? 0 : gap(all[$1].block)) })
        }
        func gap(_ b: Block?) -> CGFloat { b?.kind == .heading ? dress.size * 1.6 : dress.size }
        let plain = dress.size
        var laid = lay()
        if dress.look != nil { for a: CGFloat in [0.19, 0.13] where laid.tall * 0.88 > bottom - top { about = a } }
        let space = bottom - top
        // a short page is set larger, so it doesn't huddle at the top of the paper
        for k: CGFloat in [1.6, 1.4, 1.2] where laid.tall < space * 0.62 && dress.size == plain {
            dress.size = plain * k
            let larger = lay()
            if larger.tall <= space * 0.92 { laid = larger } else { dress.size = plain }
        }
        // and one that would spill a few lines onto a second page is set a little smaller
        for k: CGFloat in [0.94, 0.88, 0.82] where laid.tall > space && laid.tall < space * 1.2 {
            dress.size = plain * k
            let smaller = lay()
            if smaller.tall <= space { laid = smaller } else { dress.size = plain }
        }
        // a look's art takes room that a diagram can give
        for k: CGFloat in [0.88, 0.76] where laid.tall > space && dress.look != nil && h.blocks.contains(where: { $0.kind == .diagram }) {
            dress.size = plain * 0.9
            dress.wide = wide * k
            let smaller = lay()
            if smaller.tall <= space { laid = smaller } else { dress.size = plain; dress.wide = nil }
        }
        // what is left of a page to write on goes to the writing
        if h.blocks.contains(where: { $0.kind.hasRows || $0.hint != nil }) {
            for r: CGFloat in [3.4, 3.1, 2.8, 2.5, 2.3] where laid.tall <= space && dress.room == 2.1 {
                dress.room = r
                let roomier = lay()
                if roomier.tall <= space { laid = roomier } else { dress.room = 2.1 }
            }
        }
        let (all, sizes, _) = laid
        open()
        let first = y
        for i in all.indices {
            let block = all[i].block, s = sizes[i]
            let gap = i == 0 ? 0 : gap(block)
            // a heading never stands alone at the foot of a page
            let need = s.height + (block?.kind == .heading && i + 1 < all.count ? min(sizes[i + 1].height, 120) + dress.size : 0)
            if y > (number == 1 ? first : margin), y + gap + need > bottom { c.endPDFPage(); open() } else { y += gap }
            let k = min(1, (bottom - y) / s.height)
            all[i].drawn.render { _, paint in
                c.saveGState()
                c.translateBy(x: margin, y: page.height - y - s.height * k)
                c.scaleBy(x: k, y: k)
                paint(c)
                c.restoreGState()
            }
            y += s.height * k
        }
        c.endPDFPage()

        func draw(_ v: some View, at top: CGFloat, _ c: CGContext, left: CGFloat? = nil) {
            ImageRenderer(content: v).render { s, paint in
                c.saveGState()
                c.translateBy(x: left ?? margin, y: page.height - top - s.height)
                paint(c)
                c.restoreGState()
            }
        }
    }

    private static func size(_ r: ImageRenderer<AnyView>) -> CGSize {
        var s = CGSize.zero
        r.render { size, _ in s = size }
        return s
    }

    /// A card on a page of its own.
    private static func print(_ card: SavedCard, into c: CGContext) {
        let page = paper, sides: [Side] = card.back == nil ? [.front] : [.front, .back]
        let room = (page.height - 2 * margin - CGFloat(sides.count - 1) * 24) / CGFloat(sides.count)
        c.beginPDFPage(nil)
        for (i, side) in sides.enumerated() {
            guard let picture = UIImage(contentsOfFile: Shelf.clean(card.id, side).path)?.cgImage else { continue }
            let k = min((page.width - 2 * margin) / CGFloat(picture.width), room / CGFloat(picture.height)), w = CGFloat(picture.width) * k, h = CGFloat(picture.height) * k
            c.draw(picture, in: CGRect(x: (page.width - w) / 2, y: page.height - margin - CGFloat(i) * (room + 24) - (room + h) / 2, width: w, height: h))
        }
        c.endPDFPage()
    }

    /// Everything named, in order, as one PDF.
    static func pdf(_ pages: [Client.Page], named name: String, _ library: Library) -> URL? {
        let at = file(name, "pdf")
        var box = CGRect(origin: .zero, size: paper)
        guard let c = CGContext(at as CFURL, mediaBox: &box, [kCGPDFContextTitle: name] as CFDictionary) else { return nil }
        for p in pages {
            switch p {
            case .card(let id): if let card = library[id] { print(card, into: c) }
            case .handout(let id): if let h = library.anyHandout(id) { print(h, into: c) }
            }
        }
        c.closePDF()
        return at
    }

    /// A handout in one piece, its art across its top, for a phone or a card.
    static func sheet(_ h: Handout, _ dress: Dress, _ wide: CGFloat, across: CGFloat? = nil, art: CGFloat = 0.34) -> some View {
        VStack(spacing: 0) {
            if let look = dress.look { LookArt(look: look, wide: across ?? wide, about: art) }
            VStack(alignment: .leading, spacing: dress.size * 1.2) { ForEach(Array(pieces(h, dress).enumerated()), id: \.offset) { $0.element } }
                .padding(24).padding(.top, dress.look == nil ? 0 : -6).frame(width: wide)
            // on a card taller than its words, what there is for the foot stays at the foot
            if let look = dress.look { Spacer(minLength: 0); LookFoot(look: look, wide: across ?? wide).padding(.top, -8) }
        }
        .background { if let look = dress.look { PagePaper(look: look, top: LookArt.tall(look, across ?? wide, art)) } }
    }

    /// One tall picture, as wide as a phone.
    static func picture(_ h: Handout, scale: CGFloat = 3) -> UIImage? {
        let dress = Dress(h, on: .phone)
        let r = ImageRenderer(content: sheet(h, dress, 390).background(dress.ground))
        r.scale = scale
        r.isOpaque = true
        // its height is seldom a whole number of pixels, and what is left over of the last row comes out black
        guard let image = r.uiImage, let whole = image.cgImage, let cut = whole.cropping(to: CGRect(x: 0, y: 0, width: whole.width, height: whole.height - 1)) else { return nil }
        return UIImage(cgImage: cut, scale: scale, orientation: .up)
    }

    /// Pictures of everything named, for a message.
    static func pictures(_ pages: [Client.Page], _ library: Library) -> [URL] {
        pages.enumerated().flatMap { i, p -> [URL] in
            switch p {
            case .card(let id):
                guard let card = library[id] else { return [] }
                return card.back == nil ? [Shelf.clean(id, .front)] : [Shelf.clean(id, .front), Shelf.clean(id, .back)]
            case .handout(let id):
                // a typed card goes as the card it is
                if let card = library[id], card.long != true { return [Shelf.clean(id, .front)] }
                guard let h = library.anyHandout(id), let png = picture(h)?.pngData() else { return [] }
                let at = file("\(i + 1) \(h.name)", "png")
                return (try? png.write(to: at, options: .atomic)) == nil ? [] : [at]
            }
        }
    }

    static func file(_ name: String, _ kind: String) -> URL {
        let plain = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-").prefix(80)
        return URL.temporaryDirectory.appending(path: "\(plain.isEmpty ? "Handout" : String(plain)).\(kind)")
    }
}
