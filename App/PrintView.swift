import CardKit
import PDFKit
import SwiftUI

/// Pages of a card to print and cut out.
struct PrintView: View {
    @Environment(Library.self) private var library
    let id: UUID
    @State private var sheet: Sheet
    @State private var page: URL?
    @State private var preview: UIImage?

    init(id: UUID, sheet: Sheet = .copies) { self.id = id; _sheet = State(initialValue: sheet) }

    enum Sheet: String, CaseIterable { case copies = "Cards", handouts = "Cards with code", labels = "Codes only" }
    private struct Wanted: Equatable { var sheet: Sheet; var changed: Date?; var link: URL? }

    var body: some View {
        if let card = library[id] {
            List {
                Section {
                    Picker("Page", selection: $sheet) { ForEach(Sheet.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                    if sheet != .copies, card.online == nil {
                        NavigationLink(value: UseView.Next.code) { Choice(title: "Make its QR code first", icon: "qrcode") }
                    } else if let preview {
                        Image(uiImage: preview).resizable().scaledToFit().frame(maxWidth: .infinity).frame(height: 400).border(.quaternary).accessibilityLabel("The page to print")
                    } else { GemWait().frame(maxWidth: .infinity).frame(height: 400) }
                } footer: { if preview != nil { Text("\(Page.count(sheet, card)) to a page, to cut apart.") } }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.paper)
            .foot { if let page { ShareLink(item: page) { MainLabel("Print or share") }.mainButton() } }
            .navigationTitle("Print")
            .navigationBarTitleDisplayMode(.inline)
            .task(id: Wanted(sheet: sheet, changed: library[id]?.changed, link: card.online?.url)) { await draw(card) }
        }
    }

    private func draw(_ card: SavedCard) async {
        guard sheet == .copies || card.online != nil else { page = nil; preview = nil; return }
        let sheet = sheet
        let made = await Studio.off { () -> (URL, UIImage)? in
            guard let picture = UIImage(contentsOfFile: Shelf.clean(card.id, .front).path) else { return nil }
            let code = card.online.flatMap { qrCode($0.url) }, bounds = CGRect(x: 0, y: 0, width: 612, height: 792)
            let at = URL.temporaryDirectory.appending(path: "\(card.title.replacingOccurrences(of: "/", with: "-")) \(sheet.rawValue).pdf")
            do { try UIGraphicsPDFRenderer(bounds: bounds).writePDF(to: at) { c in c.beginPage(); Page.draw(sheet, picture, code, card) } } catch { return nil }
            let image = UIGraphicsImageRenderer(bounds: bounds).image { c in UIColor.white.setFill(); c.fill(bounds); Page.draw(sheet, picture, code, card) }
            return (at, image)
        }
        if Task.isCancelled { return }
        page = made?.0
        preview = made?.1
    }
}

/// A handout as it prints.
struct PagePrint: View {
    @Environment(Library.self) private var library
    let id: UUID
    @State private var pdf: URL?
    @State private var sheets: [UIImage] = []

    var body: some View {
        if let h = library.handout(id) {
            ScrollView {
                VStack(spacing: 16) {
                    ForEach(Array(sheets.enumerated()), id: \.offset) { i, picture in
                        Image(uiImage: picture).resizable().scaledToFit().shadow(color: .black.opacity(0.15), radius: 8, y: 3).accessibilityLabel("Page \(i + 1) of \(sheets.count)")
                    }
                }
                .padding(.horizontal, 30).padding(.vertical, 16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay { if sheets.isEmpty { GemWait() } }
            .background(Theme.paper)
            .foot { Button { if let pdf { printOut(pdf, h.name) } } label: { MainLabel("Print") }.mainButton().disabled(pdf == nil) }
            .navigationTitle("Print")
            .navigationBarTitleDisplayMode(.inline)
            .task {
                // the screen arrives before the drawing, which holds everything up
                if pdf == nil { try? await Task.sleep(for: .milliseconds(450)) }
                guard !Task.isCancelled, pdf == nil, let made = Press.pdf([.handout(id)], named: h.name, library) else { return }
                pdf = made
                guard let all = PDFDocument(url: made) else { return }
                sheets = (0..<all.pageCount).compactMap { all.page(at: $0)?.thumbnail(of: CGSize(width: 1224, height: 1584), for: .mediaBox) }
            }
        }
    }
}

/// A card's page online, and the QR code that opens it.
struct CodePage: View {
    @Environment(Library.self) private var library
    let id: UUID
    @State private var asking = false
    @State private var password = ""
    @State private var busy = false
    @State private var told: String?
    @State private var removing = false

    var body: some View {
        if let card = library[id] {
            List { online(card) }
                .scrollContentBackground(.hidden)
                .background(Theme.paper)
                .navigationTitle("QR code")
                .navigationBarTitleDisplayMode(.inline)
                .alert("Password for putting cards online", isPresented: $asking) {
                    SecureField("Password", text: $password)
                    Button("Continue") { put(card, password) }
                    Button("Cancel", role: .cancel) {}
                }
        }
    }

    @ViewBuilder private func online(_ card: SavedCard) -> some View {
        Section {
            if let on = card.online {
                if let code = qrCode(on.url) { Image(uiImage: code).interpolation(.none).resizable().scaledToFit().frame(maxWidth: .infinity).frame(height: 200).padding(8).background(.white).accessibilityLabel("QR code for \(card.title)") }
                NavigationLink(value: UseView.Next.printed) { Label("Print it with the card", systemImage: "printer") }
                ShareLink(item: on.url) { Label("Share the link", systemImage: "link") }
                Button("Update the online card", systemImage: "arrow.triangle.2.circlepath") { put(card) }.disabled(busy)
                Button("Take it offline", systemImage: "icloud.slash", role: .destructive) { removing = true }.disabled(busy)
                    .confirmationDialog("Take it offline? Printed codes will stop working.", isPresented: $removing, titleVisibility: .visible) { Button("Take it offline", role: .destructive) { takeDown(card) } }
            } else {
                Button("Put it online and make its code", systemImage: "icloud.and.arrow.up") { put(card) }.disabled(busy)
            }
            if busy { GemWait().frame(maxWidth: .infinity) }
            if let told { Text(told).font(.callout) }
        } footer: {
            Text("A QR code opens the card from a page online. Anyone with the code can see it, so leave out names and anything private.")
        }
    }

    private func put(_ card: SavedCard, _ password: String? = nil) {
        busy = true
        told = nil
        Task {
            defer { busy = false }
            var card = card
            do {
                if let password { try await Online.enter(password: password); self.password = "" }
                // the key is kept here before the card is sent, so a lost answer can't strand it online
                if card.key == nil { card.key = Online.newKey(); library.keep(card) }
                let on = try await Online.put(card, key: card.key!)
                guard var now = library[id] else { return }
                now.online = on
                library.keep(now)
            } catch let e as Online.Failure where e.status == 401 {
                // never got in, so nothing is online under this key
                if var now = library[id], now.online == nil { now.key = nil; library.keep(now) }
                if password != nil { told = e.errorDescription }
                asking = true
            } catch let e as Online.Failure where e.status == 404 && card.online != nil {
                if var now = library[id] { now.online = nil; library.keep(now) }
                told = "That card was taken offline. You can put it online again, with a new QR code."
            } catch { told = error.localizedDescription }
        }
    }

    private func takeDown(_ card: SavedCard) {
        guard let key = card.key else { return }
        busy = true
        told = nil
        Task {
            defer { busy = false }
            do { try await Online.remove(key: key) } catch let e as Online.Failure where e.status == 404 {} catch { told = error.localizedDescription; return }
            if var now = library[id] { now.online = nil; now.key = nil; library.keep(now) }
        }
    }
}

/// Letter pages, in points: 72 an inch.
private enum Page {
    /// How many come out of one page.
    static func count(_ sheet: PrintView.Sheet, _ card: SavedCard) -> Int { switch sheet { case .labels: 12; case .handouts: 3; case .copies: Int(10.6 / inches(card).1) } }

    /// A card's real size, lying on its long side.
    static func inches(_ card: SavedCard) -> (CGFloat, CGFloat) { switch card.front.size { case .threeByFive: (5, 3); case .fourBySix: (6, 4); case .fiveByEight: (8, 5); case .square: (4, 4) } }

    static func draw(_ sheet: PrintView.Sheet, _ card: UIImage, _ code: UIImage?, _ saved: SavedCard) {
        let W: CGFloat = 612, H: CGFloat = 792, inch: CGFloat = 72
        switch sheet {
        case .labels:
            let s = 2.5 * inch, x0 = (W - 3 * s) / 2, y0 = (H - 4 * s) / 2
            for i in 0..<12 {
                let r = CGRect(x: x0 + CGFloat(i % 3) * s, y: y0 + CGFloat(i / 3) * s, width: s, height: s)
                cut(r)
                qr(code, CGRect(x: r.minX + 0.35 * inch, y: r.minY + 0.14 * inch, width: 1.8 * inch, height: 1.8 * inch))
                words(saved.name, CGRect(x: r.minX + 10, y: r.minY + 2 * inch, width: s - 20, height: 30), 11)
            }
        case .handouts:
            let w = 6 * inch, h = 3.4 * inch, x = (W - w) / 2, y0 = (H - 3 * h) / 2
            for i in 0..<3 {
                let y = y0 + CGFloat(i) * h
                cut(CGRect(x: x, y: y, width: w, height: h))
                let box = fit(card.size, CGRect(x: x + 14, y: y + 14, width: 3.7 * inch, height: h - 28))
                card.draw(in: box)
                UIColor.lightGray.setStroke()
                UIBezierPath(rect: box).stroke()
                qr(code, CGRect(x: x + 4.05 * inch, y: y + 0.45 * inch, width: 1.8 * inch, height: 1.8 * inch))
                words("Scan to keep this card on your phone", CGRect(x: x + 4.05 * inch, y: y + 2.35 * inch, width: 1.8 * inch, height: 40), 11)
            }
        case .copies:  // at its real size, lying on its long side
            let real = inches(saved), w = real.0 * inch, h = real.1 * inch, n = count(sheet, saved), y0 = (H - CGFloat(n) * h) / 2
            let flat = card.size.width >= card.size.height ? card : UIImage(cgImage: card.cgImage!, scale: 1, orientation: .left)
            for i in 0..<n { let r = CGRect(x: (W - w) / 2, y: y0 + CGFloat(i) * h, width: w, height: h); flat.draw(in: r); cut(r) }
        }
    }

    private static func fit(_ s: CGSize, _ r: CGRect) -> CGRect {
        let k = min(r.width / s.width, r.height / s.height)
        return CGRect(x: r.midX - s.width * k / 2, y: r.midY - s.height * k / 2, width: s.width * k, height: s.height * k)
    }

    private static func cut(_ r: CGRect) {
        let p = UIBezierPath(rect: r)
        p.lineWidth = 0.5
        p.setLineDash([3, 3], count: 2, phase: 0)
        UIColor.gray.setStroke()
        p.stroke()
    }

    /// Every square as its own rectangle, so it prints sharp.
    private static func qr(_ code: UIImage?, _ r: CGRect) {
        guard let code, let cg = code.cgImage, let p = Pixels(code, long: CGFloat(cg.width)) else { return }
        let k = r.width / CGFloat(p.width + 6)
        UIColor.black.setFill()
        for y in 0..<p.height {
            for x in 0..<p.width where p.data[(y * p.width + x) * 4] < 128 {
                // a hair over, so no line of paper shows between two
                UIRectFill(CGRect(x: r.minX + CGFloat(x + 3) * k, y: r.minY + CGFloat(y + 3) * k, width: k + 0.05, height: k + 0.05))
            }
        }
    }

    private static func words(_ s: String, _ r: CGRect, _ size: CGFloat) {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        s.draw(with: r, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: [.font: UIFont.systemFont(ofSize: size, weight: .semibold), .foregroundColor: UIColor.black, .paragraphStyle: style], context: nil)
    }
}
