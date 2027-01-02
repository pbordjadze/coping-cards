import SwiftUI

/// Cards and handouts with the whole screen to themselves: pinch or tap twice to come closer, swipe for the next one, and
/// tap to put the controls away.
struct Reader: View {
    /// One side of a card, or a whole handout.
    enum Leaf: Identifiable {
        case side(SavedCard, Side), handout(Handout)
        var id: String { switch self { case .side(let c, let s): "\(c.id) \(s)"; case .handout(let h): "\(h.id)" } }
        var name: String { switch self { case .side(let c, let s): s == .front ? c.title : "\(c.title), back"; case .handout(let h): h.name } }
        var words: String { switch self { case .side(let c, let s): s == .front ? [c.title, c.words ?? ""].filter { !$0.isEmpty }.joined(separator: ". ") : name; case .handout(let h): ([h.name] + h.blocks.flatMap(\.said)).filter { !$0.isEmpty }.joined(separator: ". ") } }
    }

    /// What to read, and where to begin.
    struct Open: Identifiable { let id = UUID(); var leaves: [Leaf]; var first = 0 }

    var open: Open
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityVoiceOverEnabled) private var spoken
    @State private var place: String?
    @State private var bare = false

    init(_ open: Open) { self.open = open; _place = State(initialValue: open.leaves.indices.contains(open.first) ? open.leaves[open.first].id : nil) }

    var body: some View {
        let n = open.leaves.firstIndex { $0.id == place } ?? 0, controls = !bare || spoken
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 0) {
                ForEach(open.leaves) { leaf in
                    LeafView(leaf: leaf) { withAnimation(.easeInOut(duration: 0.2)) { bare.toggle() } }.containerRelativeFrame([.horizontal, .vertical])
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $place)
        .ignoresSafeArea()
        .background { Theme.paper.ignoresSafeArea() }
        .overlay(alignment: .top) {
            HStack {
                Button("Close", systemImage: "xmark") { dismiss() }.labelStyle(.iconOnly).font(.app(.headline)).buttonStyle(.glass).buttonBorderShape(.circle).controlSize(.large)
                Spacer()
                if open.leaves.count > 1 {
                    Text("\(n + 1) of \(open.leaves.count)").font(.app(.subheadline, .semibold)).monospacedDigit().foregroundStyle(Color.primary).padding(.horizontal, 16).padding(.vertical, 10).glassEffect()
                        .accessibilityAdjustableAction { way in
                            let to = way == .increment ? n + 1 : n - 1
                            if open.leaves.indices.contains(to) { withAnimation { place = open.leaves[to].id } }
                        }
                }
            }
            .padding(.horizontal, 20).padding(.top, 8)
            .opacity(controls ? 1 : 0).allowsHitTesting(controls)
        }
        .statusBarHidden(!controls)
        .persistentSystemOverlays(controls ? .automatic : .hidden)
    }
}

private struct LeafView: View {
    @Environment(Library.self) private var library
    var leaf: Reader.Leaf
    var tap: () -> Void
    @State private var image: UIImage?

    /// What there is already, smaller if need be, so nothing opens on an empty screen.
    private var ready: UIImage? {
        switch leaf {
        case .side(let c, let s): Shown.now(Shelf.clean(c.id, s), long: 2400) ?? image ?? Shown.now(Shelf.clean(c.id, s), long: 640)
        case .handout(let h): Drawn.now(h, Drawn.sharp, library) ?? image ?? Drawn.now(h, Drawn.small, library, old: true)
        }
    }

    var body: some View {
        Group { if let ready { Closer(image: ready, words: leaf.words, tap: tap) } else { MoonWait().frame(maxWidth: .infinity, maxHeight: .infinity) } }
            .task {
                switch leaf {
                case .side(let c, let s): let url = Shelf.clean(c.id, s); image = await Studio.off { Shown.read(url, long: 2400) }
                case .handout(let h):
                    if Drawn.now(h, Drawn.sharp, library) == nil { try? await Task.sleep(for: .milliseconds(450)) }
                    image = await Drawn.picture(h, Drawn.sharp, library) ?? image
                }
            }
    }
}

/// A picture as wide as the screen, to come closer to.
private struct Closer: UIViewRepresentable {
    var image: UIImage
    var words: String
    var tap: () -> Void

    func makeUIView(context: Context) -> CloserView { CloserView() }
    func updateUIView(_ v: CloserView, context: Context) { v.tap = tap; v.show(image, words) }
}

private final class CloserView: UIScrollView, UIScrollViewDelegate {
    private let picture = UIImageView()
    private var laid = CGSize.zero
    var tap: () -> Void = {}

    init() {
        super.init(frame: .zero)
        delegate = self
        maximumZoomScale = 4
        contentInsetAdjustmentBehavior = .never
        showsVerticalScrollIndicator = false
        showsHorizontalScrollIndicator = false
        picture.contentMode = .scaleAspectFill
        picture.clipsToBounds = true
        picture.layer.cornerRadius = 6
        picture.layer.cornerCurve = .continuous
        picture.isAccessibilityElement = true
        picture.accessibilityTraits = .image
        addSubview(picture)
        let twice = UITapGestureRecognizer(target: self, action: #selector(closer(_:))), once = UITapGestureRecognizer(target: self, action: #selector(tapped))
        twice.numberOfTapsRequired = 2
        once.require(toFail: twice)
        addGestureRecognizer(twice)
        addGestureRecognizer(once)
    }
    required init?(coder: NSCoder) { fatalError() }

    func show(_ image: UIImage, _ words: String) {
        picture.accessibilityLabel = words
        guard picture.image !== image else { return }
        let old = picture.image?.size
        picture.image = image
        // a sharper one of the same shape takes its place without a move
        if old.map({ abs($0.height / max(1, $0.width) - image.size.height / max(1, image.size.width)) < 0.01 }) != true { laid = .zero; setNeedsLayout() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard laid != bounds.size, bounds.width > 1, let size = picture.image?.size, size.width > 0 else { return }
        laid = bounds.size
        zoomScale = 1
        let wide = bounds.width - 32
        picture.frame = CGRect(x: 0, y: 0, width: wide, height: wide * size.height / size.width)
        contentSize = picture.frame.size
        settle()
        contentOffset = CGPoint(x: -contentInset.left, y: -contentInset.top)
    }

    /// In the middle while it is smaller than the screen, and clear of the controls when it isn't.
    private func settle() {
        let safe = window?.safeAreaInsets ?? .zero
        let side = max(16, (bounds.width - contentSize.width) / 2), over = (bounds.height - contentSize.height) / 2
        contentInset = UIEdgeInsets(top: max(safe.top + 68, over), left: side, bottom: max(safe.bottom + 20, over), right: side)
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { picture }
    func scrollViewDidZoom(_ scrollView: UIScrollView) { settle() }
    @objc private func tapped() { tap() }

    @objc private func closer(_ g: UITapGestureRecognizer) {
        if zoomScale > 1.01 { setZoomScale(1, animated: !UIAccessibility.isReduceMotionEnabled); return }
        let at = g.location(in: picture), size = CGSize(width: bounds.width / 2.2, height: bounds.height / 2.2)
        zoom(to: CGRect(x: at.x - size.width / 2, y: at.y - size.height / 2, width: size.width, height: size.height), animated: !UIAccessibility.isReduceMotionEnabled)
    }
}

extension Library {
    /// What is named, as it is read: a card's two sides one after the other.
    func leaves(_ pages: [Client.Page]) -> [Reader.Leaf] {
        pages.flatMap { p -> [Reader.Leaf] in
            if let c = self[p.id] { return c.back == nil ? [.side(c, .front)] : [.side(c, .front), .side(c, .back)] }
            return handout(p.id).map { [.handout($0)] } ?? []
        }
    }
}
