import SwiftUI
import VisionKit

/// The camera, full screen, until it reads a Hearth QR code, which it hands back once.
struct CodeScanner: View {
    let found: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Scanner(found: found)
            .ignoresSafeArea()
            .overlay(alignment: .topLeading) {
                Button("Cancel", systemImage: "xmark") { dismiss() }
                    .labelStyle(.iconOnly)
                    .font(.title3.weight(.medium))
                    .frame(width: 32, height: 32)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .padding(Space.m)
            }
            .overlay(alignment: .bottom) {
                Text("Point at the QR code on your Hearth.")
                    .font(.subheadline)
                    .padding(.horizontal, Space.m)
                    .padding(.vertical, Space.s)
                    .glassEffect(.regular, in: .capsule)
                    .padding(Space.l)
            }
            .environment(\.colorScheme, .dark)
    }
}

private struct Scanner: UIViewControllerRepresentable {
    let found: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(found: found) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])], qualityLevel: .balanced, isHighlightingEnabled: true)
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        if !scanner.isScanning { try? scanner.startScanning() }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    @MainActor final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        private var found: ((String) -> Void)?

        init(found: @escaping (String) -> Void) { self.found = found }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for case .barcode(let code) in addedItems {
                guard let text = code.payloadStringValue, HearthLink(text) != nil, let found else { continue }
                self.found = nil
                Haptics.success()
                found(text)
                return
            }
        }
    }
}
