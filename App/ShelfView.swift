import CardKit
import PhotosUI
import SwiftUI

/// Every card, and the way to a new one.
struct ShelfView: View {
    @Environment(Library.self) private var library
    @State private var path: [UUID] = []
    @State private var camera = false
    @State private var choosing = false
    @State private var chosen: PhotosPickerItem?
    @State private var scan: NewScan?

    var body: some View {
        @Bindable var library = library
        NavigationStack(path: $path) {
            Group { if library.cards.isEmpty { empty } else { grid } }
                .navigationTitle("Coping Cards")
                .navigationDestination(for: UUID.self) { CardView(id: $0) }
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Menu("Add a card", systemImage: "plus") { sources }
                    }
                }
        }
        .fullScreenCover(isPresented: $camera) { Camera { photo in camera = false; if let photo { scan = NewScan(photo: photo) } }.ignoresSafeArea() }
        .photosPicker(isPresented: $choosing, selection: $chosen, matching: .images)
        .onChange(of: chosen) { _, item in
            guard let item else { return }
            chosen = nil
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let photo = UIImage(data: data) { scan = NewScan(photo: photo) } else { library.problem = "That photo couldn't be opened." }
            }
        }
        .fullScreenCover(item: $scan) { new in ScanView(photo: new.photo) { id in scan = nil; if let id { path = [id] } } }
        .alert("Something went wrong", isPresented: Binding { library.problem != nil } set: { if !$0 { library.problem = nil } }) {} message: { Text(library.problem ?? "") }
        .onOpenURL { url in if let id = UUID(uuidString: url.lastPathComponent), library[id] != nil { path = [id] } }
        .task { await showForPictures() }
    }

    @ViewBuilder private var sources: some View {
        if UIImagePickerController.isSourceTypeAvailable(.camera) { Button("Take a photo", systemImage: "camera") { camera = true } }
        Button("Choose a photo", systemImage: "photo") { choosing = true }
    }

    private var empty: some View {
        ContentUnavailableView {
            Label("Your cards go here", systemImage: "rectangle.portrait.on.rectangle.portrait.angled")
        } description: {
            Text("Lay an index card on a plain, darker surface and take its photo.")
        } actions: {
            Button { if UIImagePickerController.isSourceTypeAvailable(.camera) { camera = true } else { choosing = true } } label: { Text("Scan a card").frame(minWidth: 180) }
                .buttonStyle(.borderedProminent).controlSize(.large)
            Button("Choose a photo") { choosing = true }
            Button("Try a sample card") { scan = NewScan.sample }
        }
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 16)], spacing: 20) {
                ForEach(library.cards) { card in
                    NavigationLink(value: card.id) {
                        VStack(alignment: .leading, spacing: 8) {
                            CardPicture(card: card, side: .front).frame(maxWidth: .infinity, minHeight: 110, maxHeight: 200)
                            Text(card.title).font(.subheadline.weight(.medium)).lineLimit(1).foregroundStyle(.primary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
    }

    /// The tests' pictures: `-show card|decorate|print|scan` opens there with the sample card.
    private func showForPictures() async {
        guard let show = UserDefaults.standard.string(forKey: "show"), let sample = NewScan.sample else { return }
        if show == "scan" { scan = sample; return }
        if library.cards.isEmpty, let photo = Pixels(sample.photo, long: 3000) {
            let (s, clean) = await Studio.off { let s = Studio.find(photo).scan; return (s, Studio.clean(Studio.straighten(photo, s), s)) }
            await library.keep(SavedCard(name: "Box breathing", front: s), .front, photo: sample.photo, clean: clean)
        }
        if show != "shelf", let id = library.cards.first?.id { path = [id] }
    }
}

struct NewScan: Identifiable {
    let id = UUID()
    let photo: UIImage
    static var sample: NewScan? { Bundle.main.url(forResource: "Sample", withExtension: "jpg").flatMap { UIImage(contentsOfFile: $0.path) }.map { NewScan(photo: $0) } }
}

/// A saved side, read again when the card changes.
struct CardPicture: View {
    var card: SavedCard
    var side: Side
    @State private var image: UIImage?
    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFit().clipShape(.rect(cornerRadius: 8)).shadow(color: .black.opacity(0.18), radius: 5, y: 2)
            } else { Color.clear }
        }
        .accessibilityLabel(side == .front ? card.title : "\(card.title), back")
        .task(id: card.changed) { let url = Shelf.clean(card.id, side); image = await Studio.off { UIImage(contentsOfFile: url.path)?.preparingForDisplay() } }
    }
}

/// The system's camera.
struct Camera: UIViewControllerRepresentable {
    var done: (UIImage?) -> Void
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let c = UIImagePickerController()
        c.sourceType = .camera
        c.delegate = context.coordinator
        return c
    }
    func updateUIViewController(_ c: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(done: done) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let done: (UIImage?) -> Void
        init(done: @escaping (UIImage?) -> Void) { self.done = done }
        func imagePickerController(_ c: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) { done(info[.originalImage] as? UIImage) }
        func imagePickerControllerDidCancel(_ c: UIImagePickerController) { done(nil) }
    }
}
