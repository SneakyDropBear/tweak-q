#if os(iOS)
import AVFoundation
import SwiftUI

struct ScannerView: View {
    /// Returns whether the code was a Tweak Q one.
    let found: (URL) -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var allowed: Bool?
    @State private var wrongCode = false

    var body: some View {
        NavigationStack {
            Group {
                switch allowed {
                case true?:
                    CameraView { text in
                        if let url = URL(string: text), found(url) { dismiss() } else { wrongCode = true }
                    }
                    .ignoresSafeArea()
                    .overlay {
                        RoundedRectangle(cornerRadius: 24).stroke(.white, lineWidth: 3).frame(width: 250, height: 250).accessibilityHidden(true)
                    }
                    .overlay(alignment: .bottom) {
                        Text(wrongCode ? "That isn’t a Tweak Q code. Scan the one under Phone remote on your Mac."
                                       : "On your Mac, click Phone remote in Tweak Q, then point the camera at the QR code.")
                            .multilineTextAlignment(.center)
                            .padding()
                            .background(.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 14))
                            .padding(24)
                    }
                case false?:
                    ContentUnavailableView {
                        Label("Camera access is off", systemImage: "camera")
                    } description: {
                        Text("Turn it on in Settings to scan the QR code, or go back and type the code instead.")
                    } actions: {
                        Link("Open Settings", destination: URL(string: UIApplication.openSettingsURLString)!).buttonStyle(.borderedProminent)
                    }
                case nil:
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle("Scan QR Code")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .task { allowed = await AVCaptureDevice.requestAccess(for: .video) && AVCaptureDevice.default(for: .video) != nil }
    }
}

private struct CameraView: UIViewRepresentable {
    let found: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> Preview {
        let view = Preview()
        view.layer.session = context.coordinator.session
        view.layer.videoGravity = .resizeAspectFill
        context.coordinator.start()
        return view
    }

    func updateUIView(_ view: Preview, context: Context) { context.coordinator.found = found }

    static func dismantleUIView(_ view: Preview, coordinator: Coordinator) { coordinator.stop() }

    final class Preview: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        override var layer: AVCaptureVideoPreviewLayer { super.layer as! AVCaptureVideoPreviewLayer }
    }

    final class Coordinator: NSObject, AVCaptureMetadataOutputObjectsDelegate {
        let session = AVCaptureSession()
        var found: (String) -> Void = { _ in }
        private let queue = DispatchQueue(label: "tweakq.camera")
        private var last: String?

        func start() {
            queue.async { [self] in
                guard let camera = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: camera) else { return }
                let output = AVCaptureMetadataOutput()
                guard session.canAddInput(input), session.canAddOutput(output) else { return }
                session.beginConfiguration()
                session.addInput(input)
                session.addOutput(output)
                output.setMetadataObjectsDelegate(self, queue: .main)
                output.metadataObjectTypes = [.qr]
                session.commitConfiguration()
                session.startRunning()
            }
        }

        func stop() {
            found = { _ in }
            queue.async { [session] in session.stopRunning() }
        }

        func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
            // The camera reports the same code many times a second.
            guard let text = (objects.first as? AVMetadataMachineReadableCodeObject)?.stringValue, text != last else { return }
            last = text
            found(text)
        }
    }
}
#endif
