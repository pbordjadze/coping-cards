import AVFoundation
import SwiftUI
import VisionKit

/// Points the camera at a card's QR code and brings the card in, for whoever was given a printed one.
struct CodeView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var ready: Bool?
    @State private var parcel: Parcel?
    @State private var busy = false
    @State private var told: String?

    static var possible: Bool { DataScannerViewController.isSupported }

    var body: some View {
        if let parcel { ParcelView(parcel: parcel) } else { looking }
    }

    private var looking: some View {
        NavigationStack {
            Group {
                switch ready {
                case true?: Codes { found($0) }.ignoresSafeArea()
                case false?:
                    ContentUnavailableView {
                        Text("The camera is off").font(.display(.title2))
                    } description: { Text("Turn it on for this app to read a card's code.").font(.app(.subheadline)) } actions: {
                        Button("Open Settings") { if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) } }.buttonStyle(.glass)
                    }
                case nil: Color.clear
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.paper)
            .overlay(alignment: .bottom) {
                if ready == true {
                    Group { if busy { MoonWait(words: "Getting the card") } else { Text(told ?? "Point at the QR code printed with a card").font(.app(.callout)).multilineTextAlignment(.center) } }
                        .padding(.horizontal, 22).padding(.vertical, 14)
                        .glassEffect(.regular, in: .rect(cornerRadius: Theme.corner))
                        .padding(24)
                }
            }
            .navigationTitle("Card from a QR code")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel", systemImage: "xmark") { dismiss() } } }
        }
        .task {
            let allowed = await AVCaptureDevice.requestAccess(for: .video)
            ready = allowed && DataScannerViewController.isAvailable
        }
    }

    private func found(_ words: String) {
        guard !busy else { return }
        guard let page = Online.card(in: words) else { told = "That code isn't one of this app's cards."; return }
        busy = true
        Task {
            defer { busy = false }
            do { parcel = try await Parcel(Online.fetch(page)) } catch { told = error.localizedDescription }
        }
    }
}

/// The system's code reader.
private struct Codes: UIViewControllerRepresentable {
    var found: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let c = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])], qualityLevel: .balanced, isHighlightingEnabled: true)
        c.delegate = context.coordinator
        return c
    }
    func updateUIViewController(_ c: DataScannerViewController, context: Context) {
        context.coordinator.found = found
        if !c.isScanning { try? c.startScanning() }
    }
    static func dismantleUIViewController(_ c: DataScannerViewController, coordinator: Coordinator) { c.stopScanning() }
    func makeCoordinator() -> Coordinator { Coordinator(found) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var found: (String) -> Void
        init(_ found: @escaping (String) -> Void) { self.found = found }
        func dataScanner(_ s: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) { items.forEach(tell) }
        // tapping one tries it again
        func dataScanner(_ s: DataScannerViewController, didTapOn item: RecognizedItem) { tell(item) }
        private func tell(_ item: RecognizedItem) { if case .barcode(let b) = item, let words = b.payloadStringValue { found(words) } }
    }
}
