import AVFoundation
import SwiftUI
import UIKit

/// Live camera preview with a shutter, for scanning a card. The photo goes
/// to `onCapture`; nothing leaves the phone.
@MainActor
@Observable
final class CameraController {
    enum Status: Equatable {
        case starting
        case running
        /// No camera (the simulator) or the user said no.
        case unavailable(String)
    }

    private(set) var status: Status = .starting
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private var delegate: PhotoDelegate?
    private var configured = false

    func start() async {
        guard AVCaptureDevice.default(for: .video) != nil else {
            status = .unavailable("There's no camera here. Choose a photo of the card instead.")
            return
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            break
        case .notDetermined:
            guard await AVCaptureDevice.requestAccess(for: .video) else { return denied() }
        default:
            return denied()
        }
        if !configured { configure() }
        // AVCaptureSession is thread-safe for start/stop; run it off the main thread.
        nonisolated(unsafe) let session = session
        await Task.detached { session.startRunning() }.value
        status = session.isRunning ? .running : .unavailable("The camera didn't start. Choose a photo instead.")
    }

    func stop() {
        nonisolated(unsafe) let session = session
        Task.detached { session.stopRunning() }
    }

    func capture(_ onPhoto: @escaping @MainActor (UIImage) -> Void) {
        guard status == .running else { return }
        let delegate = PhotoDelegate { [weak self] image in
            Task { @MainActor in
                self?.delegate = nil
                if let image { onPhoto(image) }
            }
        }
        self.delegate = delegate
        output.capturePhoto(with: AVCapturePhotoSettings(), delegate: delegate)
    }

    private func denied() {
        status = .unavailable("\(AppBrand.name) can't use the camera. Allow it in Settings, or choose a photo of the card.")
    }

    private func configure() {
        session.beginConfiguration()
        session.sessionPreset = .photo
        if let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
           let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) {
            session.addInput(input)
            // Cards are held close: focus near, and keep refocusing.
            try? device.lockForConfiguration()
            if device.isAutoFocusRangeRestrictionSupported { device.autoFocusRangeRestriction = .near }
            if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
            device.unlockForConfiguration()
        }
        if session.canAddOutput(output) { session.addOutput(output) }
        session.commitConfiguration()
        configured = true
    }
}

private final class PhotoDelegate: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    let done: (UIImage?) -> Void
    init(done: @escaping (UIImage?) -> Void) { self.done = done }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        done(photo.fileDataRepresentation().flatMap(UIImage.init(data:)))
    }
}

/// The preview layer in SwiftUI.
struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}

    final class PreviewView: UIView {
        override static var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        // swiftlint:disable:next force_cast
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }
}
