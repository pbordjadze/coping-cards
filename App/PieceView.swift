import CardKit
import SwiftUI

/// How one piece of a page looks: the same few tools whatever it is, then the ones of its kind.
struct PieceView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var block: Block
    var dress: Dress
    var duplicate: () -> Void
    var remove: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                if block.kind == .diagram { diagram }
                if block.kind.hasRows { Section { Stepper(rowsName, value: $block.rows, in: 1...14) } }
                if block.kind == .table || block.kind == .blanks { Section { columns } }
                if block.kind.isPicture { Section { Picker("Size", selection: $block.width) { Text("Small").tag(Block.Width.small); Text("Medium").tag(Block.Width.medium); Text("Large").tag(Block.Width.large) }.pickerStyle(.segmented) } }
                if block.kind == .divider {
                    Section { Picker("Divider", selection: $block.mark.or(.line)) { ForEach(Block.Mark.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented) }
                }
                if block.kind.hasWords { words }
                if block.kind != .space, !block.kind.isPicture { Section(named: "Color") { Swatches(color: $block.color, own: block.kind == .words ? dress.ink : dress.accent) } }
                if block.kind != .space, block.kind != .divider {
                    Section { Picker("Behind it", selection: $block.frame.or(.bare)) { ForEach(Block.Frame.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented) } header: { Text("Behind it").font(.sectionName) }
                }
                Section {
                    Button("Duplicate", systemImage: "plus.square.on.square") { duplicate(); dismiss() }
                    Button("Remove", systemImage: "trash", role: .destructive) { remove(); dismiss() }
                }
            }
            .navigationTitle(block.diagram?.rawValue ?? block.kind.rawValue)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", systemImage: "checkmark") { dismiss() } } }
        }
        .tint(Theme.accent)
        .presentationDetents([.medium, .large])
        .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        // the page's colours would come through the system's glass
        .presentationBackground(Theme.paper)
    }

    private var rowsName: String { switch block.kind { case .table: "Rows: \(block.rows)"; case .space: "Height: \(block.rows)"; default: "Lines: \(block.rows)" } }

    private var diagram: some View {
        Section {
            Picker("Diagram", selection: $block.diagram.or(.venn)) { ForEach(Diagram.allCases) { Text($0.rawValue).tag($0) } }
            if let parts = block.diagram?.parts { Stepper("Parts: \(block.diagram?.count(block.rows) ?? 0)", value: Binding { block.diagram?.count(block.rows) ?? 0 } set: { block.rows = $0 }, in: parts) }
        } footer: { Text("Tap a part to type in it. One left empty prints blank, to write in by hand.").font(.app(.footnote)) }
    }

    private var columns: some View {
        Stepper(block.kind == .table ? "Columns: \(block.items.count)" : "Blanks: \(block.items.count)", value: Binding { block.items.count } set: { n in
            while block.items.count < n { block.items.append("") }
            if block.items.count > n, n > 0 { block.items.removeLast(block.items.count - n) }
        }, in: 1...(block.kind == .table ? 5 : 3))
    }

    private var words: some View {
        Section(named: "Words") {
            NavigationLink { FaceList(face: $block.face, same: "Same as the page") } label: { LabeledContent("Font", value: block.face.map(Faces.name) ?? "Same as the page") }
            Stepper("Size: \(Int((block.size ?? 1) * 100))%", value: $block.size.or(1), in: 0.6...3, step: 0.1)
            HStack(spacing: 14) {
                let bold = block.bold ?? (block.kind == .heading), italic = block.italic == true
                mark("Bold", "bold", bold) { block.bold = !bold }
                mark("Italic", "italic", italic) { block.italic = !italic }
                Spacer()
                if block.kind.aligns {
                    Picker("Alignment", selection: $block.align.or(.left)) { ForEach(Block.Align.allCases, id: \.self) { a in Image(systemName: a.icon).accessibilityLabel(a.rawValue).tag(a) } }
                        .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 160)
                }
            }
        }
    }

    private func mark(_ name: String, _ icon: String, _ on: Bool, _ tap: @escaping () -> Void) -> some View {
        Button(action: tap) { Image(systemName: icon).fontWeight(.semibold).foregroundStyle(on ? Color.white : Color.primary).frame(width: 44, height: 34).background(on ? Theme.signature : Color(.tertiarySystemFill), in: .capsule) }
            .buttonStyle(.plain).accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
    }
}

extension Binding {
    /// A choice that is nothing until it is made.
    func or<T>(_ usual: T) -> Binding<T> where Value == T? { Binding<T> { wrappedValue ?? usual } set: { wrappedValue = $0 } }
}

/// The app's few colours, and any other.
struct Swatches: View {
    @Binding var color: Tint?
    /// What it is when nothing is chosen.
    var own: Color
    private static let few: [(name: String, tint: Tint)] = [
        ("Leaf", Tint(0.302, 0.431, 0.122)), ("Plum", Tint(0.482, 0.247, 0.494)), ("Blue", Tint(0.07, 0.22, 0.58)), ("Berry", Tint(0.64, 0.08, 0.29)), ("Teal", Tint(0.10, 0.42, 0.47)), ("Green", Tint(0.24, 0.45, 0.16)),
        ("Orange", Tint(0.78, 0.36, 0.07)), ("Purple", Tint(0.38, 0.22, 0.60)), ("Black", Tint(0, 0, 0)),
    ]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                dot(nil, own, "As it was")
                ForEach(Self.few, id: \.name) { dot($0.tint, $0.tint.color, $0.name) }
                ColorPicker("Any color", selection: Binding { color?.color ?? own } set: { color = Tint($0) }, supportsOpacity: false).labelsHidden()
            }
            .padding(.vertical, 4).padding(.horizontal, 2)
        }
    }

    private func dot(_ value: Tint?, _ shown: Color, _ name: String) -> some View {
        Button { color = value } label: {
            // a dark page's own colour is nearly white
            Circle().fill(shown).strokeBorder(.primary.opacity(0.2), lineWidth: 0.5).frame(width: 32, height: 32)
                .overlay { if value == nil { Image(systemName: "arrow.uturn.backward").font(.caption.bold()).foregroundStyle(Tint(shown).light > 0.55 ? .black : .white) } }
                .padding(4).overlay { if color == value { Circle().strokeBorder(.tint, lineWidth: 2.5) } }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name).accessibilityAddTraits(color == value ? .isSelected : [])
    }
}

extension Tint {
    init(_ c: Color) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        UIColor(c).getRed(&r, green: &g, blue: &b, alpha: nil)
        self.init(Float(min(max(r, 0), 1)), Float(min(max(g, 0), 1)), Float(min(max(b, 0), 1)))
    }
}
