import AVFoundation
import Shared
import SwiftUI
import Vision
import VisionKit

/// Point the camera at a teacher's invite: reads the QR code or the written code.
/// Pictures are only looked at on the iPhone, nothing is saved or sent.
struct InviteScannerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    let onCode: (String) -> Void

    private enum Access { case asking, allowed, denied, unsupported }

    @State private var access = Access.asking
    @State private var failed = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            switch access {
            case .asking:
                ProgressView().tint(.white)
            case .allowed where !failed:
                InviteScanner(onCode: onCode, onFailure: { failed = true })
                    .ignoresSafeArea()
                VStack {
                    Text("Point the camera at the QR code or the written code")
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
                        .padding()
                    Spacer()
                }
            case .denied:
                VStack(spacing: 16) {
                    message("2 Tiempo may not use the camera. Allow it in the settings, or enter the code by hand.")
                    Button("Open settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                    .buttonStyle(.borderedProminent)
                }
            case .unsupported:
                message("Scanning does not work on this device. Enter the code by hand.")
            default:
                message("The camera could not be started. Enter the code by hand.")
            }
            VStack {
                Spacer()
                Button("Enter code by hand") { dismiss() }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .tint(.white)
                    .padding(.bottom, 24)
            }
        }
        .task { await askForCamera() }
        // back from the settings, where the camera may have been allowed
        .onChange(of: scenePhase) {
            if scenePhase == .active, access == .denied { Task { await askForCamera() } }
        }
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 32)
    }

    private func askForCamera() async {
        guard DataScannerViewController.isSupported else {
            access = .unsupported // simulator
            return
        }
        access = await AVCaptureDevice.requestAccess(for: .video) ? .allowed : .denied
    }
}

/// Apple's scanner for QR codes and text.
private struct InviteScanner: UIViewControllerRepresentable {
    let onCode: (String) -> Void
    let onFailure: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onCode: onCode, onFailure: onFailure)
    }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr]), .text(languages: ["en-US"])],
            qualityLevel: .balanced,
            recognizesMultipleItems: true,
            isHighFrameRateTrackingEnabled: false,
            isGuidanceEnabled: false,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        guard !scanner.isScanning else { return }
        do {
            try scanner.startScanning()
        } catch {
            // not while SwiftUI is updating the view
            Task { @MainActor in onFailure() }
        }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    @MainActor
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        private let onCode: (String) -> Void
        private let onFailure: () -> Void
        private var visible: [RecognizedItem] = []
        private var done = false

        init(onCode: @escaping (String) -> Void, onFailure: @escaping () -> Void) {
            self.onCode = onCode
            self.onFailure = onFailure
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            look(at: allItems)
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didUpdate updatedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            look(at: allItems)
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didRemove removedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            visible = allItems
        }

        func dataScanner(_ dataScanner: DataScannerViewController, becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) {
            onFailure()
        }

        private func look(at items: [RecognizedItem]) {
            visible = items
            if let code = qrCode() {
                finish(code)
            } else if let code = writtenCode() {
                // text is misread now and then (8/B, 5/S): it must still say the same a moment later
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 500_000_000)
                    if self.writtenCode() == code { self.finish(code) }
                }
            }
        }

        private func qrCode() -> String? {
            for case .barcode(let barcode) in visible {
                if let code = JoinLinks.shared.codeFrom(text: barcode.payloadStringValue) { return code }
            }
            return nil
        }

        private func writtenCode() -> String? {
            for case .text(let text) in visible {
                if let code = JoinLinks.shared.codeFromScan(text: text.transcript) { return code }
            }
            return nil
        }

        private func finish(_ code: String) {
            guard !done else { return }
            done = true
            onCode(code)
        }
    }
}
