//
//  CameraView.swift
//  PhysioMe
//
//  Created by Raeez Jaldin on 29/10/2025.
//

import SwiftUI
import AVFoundation

struct CameraFrameMetadata {
    let rotationAngle: CGFloat
    let isMirrored: Bool
    let interfaceOrientation: UIInterfaceOrientation?
}

struct CameraView: UIViewRepresentable {
    let sampleHandler: (CMSampleBuffer, CMVideoDimensions, CameraFrameMetadata) -> Void
    var desiredZoomFactor: CGFloat = 1.4

    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView()
        context.coordinator.attach(preview: v)
        context.coordinator.updateDesiredZoomFactor(desiredZoomFactor)
        context.coordinator.startIfAuthorized()
        return v
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {
        context.coordinator.updateDesiredZoomFactor(desiredZoomFactor)
    }
    func makeCoordinator() -> Coordinator { Coordinator(sampleHandler: sampleHandler, desiredZoomFactor: desiredZoomFactor) }

    final class Coordinator: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
        private let session = AVCaptureSession()
        private let sessionQueue = DispatchQueue(label: "camera.session.queue")
        private let output = AVCaptureVideoDataOutput()
        private let frameQueue = DispatchQueue(label: "camera.frames.queue")
        private weak var preview: PreviewView?
        private var cameraDevice: AVCaptureDevice?
        private var desiredZoomFactor: CGFloat

        private let sampleHandler: (CMSampleBuffer, CMVideoDimensions, CameraFrameMetadata) -> Void
        private var authorized = false
        private var isConfigured = false
        private var isRunning = false
#if DEBUG
        private var frameCount = 0
        private var lastFrameLogTime: CFTimeInterval = 0
#endif

        // iOS 18+ notification names with fallback
        private var sessionWasInterruptedName: Notification.Name {
            if #available(iOS 18.0, *) { return AVCaptureSession.wasInterruptedNotification }
            else { return .AVCaptureSessionWasInterrupted }
        }
        private var sessionInterruptionEndedName: Notification.Name {
            if #available(iOS 18.0, *) { return AVCaptureSession.interruptionEndedNotification }
            else { return .AVCaptureSessionInterruptionEnded }
        }
        private var sessionRuntimeErrorName: Notification.Name {
            if #available(iOS 18.0, *) { return AVCaptureSession.runtimeErrorNotification }
            else { return .AVCaptureSessionRuntimeError }
        }

        init(
            sampleHandler: @escaping (CMSampleBuffer, CMVideoDimensions, CameraFrameMetadata) -> Void,
            desiredZoomFactor: CGFloat
        ) {
            self.sampleHandler = sampleHandler
            self.desiredZoomFactor = desiredZoomFactor
            super.init()
            addLifecycleObservers()
        }

        deinit { NotificationCenter.default.removeObserver(self) }
        func attach(preview: PreviewView) { self.preview = preview }

        // MARK: Authorization
        func startIfAuthorized() {
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized:
                authorized = true
#if DEBUG
                debugLog("Camera permission already authorized.")
#endif
                configureAndStart()
            case .notDetermined:
                AVCaptureDevice.requestAccess(for: .video) { [weak self] ok in
                    DispatchQueue.main.async {
                        self?.authorized = ok
#if DEBUG
                        self?.debugLog(ok ? "Camera permission granted." : "Camera permission denied after prompt.")
#endif
                        self?.configureAndStart()
                    }
                }
            default:
                authorized = false; print("❌ Camera access denied")
            }
        }

        // MARK: Configure & Start
        private func configureAndStart() {
            guard authorized else { return }
            sessionQueue.async {
                if !self.isConfigured { self.configureSession() }
                self.startSession()
            }
        }

        private func configureSession() {
            guard let preview else { return }
            session.beginConfiguration()
            session.sessionPreset = .high

            // Prefer ultra-wide front camera for better full-body framing when available.
            let discovery = AVCaptureDevice.DiscoverySession(
                deviceTypes: [.builtInUltraWideCamera, .builtInWideAngleCamera],
                mediaType: .video,
                position: .front
            )

            guard let device = discovery.devices.first
                    ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
                  let input = try? AVCaptureDeviceInput(device: device),
                  session.canAddInput(input) else {
                print("❌ Could not create camera input")
                session.commitConfiguration(); return
            }
            cameraDevice = device
            session.addInput(input)

            // Apply hardware zoom at the AVCaptureDevice level so both the preview and
            // Vision pose pipeline receive the same cropped framing. This tightens the
            // shot slightly without faking zoom only in the preview layer.
            setCameraZoom(factor: desiredZoomFactor)

            // Output
            output.setSampleBufferDelegate(self, queue: frameQueue)
            output.alwaysDiscardsLateVideoFrames = true
            if session.canAddOutput(output) { session.addOutput(output) }

            // Preview and sample output are kept non-mirrored so the coordinates sent
            // into Vision match the overlay and exercise math. Mirrored previews feel
            // natural, but mismatched coordinates make pose debugging unreliable.
            DispatchQueue.main.async {
                preview.videoPreviewLayer.session = self.session
                preview.videoPreviewLayer.videoGravity = .resizeAspectFill

                if let conn = preview.videoPreviewLayer.connection {
                    if conn.isVideoRotationAngleSupported(0) { conn.videoRotationAngle = 0 }
                    if conn.isVideoMirroringSupported {
                        conn.automaticallyAdjustsVideoMirroring = false
                        conn.isVideoMirrored = false
                    }
                }
            }

            // Output connection: match preview (NON-mirrored)
            if let conn = output.connection(with: .video) {
                if conn.isVideoRotationAngleSupported(0) { conn.videoRotationAngle = 0 }
                if conn.isVideoMirroringSupported {
                    conn.automaticallyAdjustsVideoMirroring = false
                    conn.isVideoMirrored = false
                }
                if conn.isVideoStabilizationSupported {
                    conn.preferredVideoStabilizationMode = .off
                }
            }

            session.commitConfiguration()
            isConfigured = true
#if DEBUG
            debugLog("Configured front camera session with non-mirrored preview/output.")
#endif
        }

        func updateDesiredZoomFactor(_ factor: CGFloat) {
            sessionQueue.async {
                self.desiredZoomFactor = factor
                self.setCameraZoom(factor: factor)
            }
        }

        private func setCameraZoom(factor: CGFloat) {
            guard let device = cameraDevice else { return }

            do {
                try device.lockForConfiguration()
                defer { device.unlockForConfiguration() }

                let minimumZoom = max(device.minAvailableVideoZoomFactor, 1.0)
                let maximumZoom = max(minimumZoom, device.maxAvailableVideoZoomFactor)
                let clampedZoom = min(max(factor, minimumZoom), maximumZoom)

                if device.isRampingVideoZoom {
                    device.cancelVideoZoomRamp()
                }

                guard abs(device.videoZoomFactor - clampedZoom) > 0.001 else { return }
                device.videoZoomFactor = clampedZoom
#if DEBUG
                debugLog(String(format: "Applied camera zoom %.2fx (requested %.2fx, range %.2f-%.2f).", clampedZoom, factor, minimumZoom, maximumZoom))
#endif
            } catch {
                print("⚠️ Could not set camera zoom: \(error)")
            }
        }

        private func startSession() {
            guard !isRunning else { return }
            session.startRunning()
            isRunning = true
#if DEBUG
            debugLog("Camera session started.")
#endif
        }

        private func stopSession() {
            guard isRunning else { return }
            session.stopRunning()
            isRunning = false
        }

        // MARK: Frames
        func captureOutput(_ output: AVCaptureOutput,
                           didOutput sampleBuffer: CMSampleBuffer,
                           from connection: AVCaptureConnection) {
            // Re-assert the capture connection settings because AVFoundation can update
            // connections as sessions resume or devices rotate.
            if connection.isVideoRotationAngleSupported(0) { connection.videoRotationAngle = 0 }
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = false
            }

#if DEBUG
            frameCount += 1
            let now = CACurrentMediaTime()
            if lastFrameLogTime == 0 {
                lastFrameLogTime = now
                debugLog("Sample buffer callback active.")
            } else if (now - lastFrameLogTime) >= 1.0 {
                let fps = Double(frameCount) / max(0.001, now - lastFrameLogTime)
                debugLog(String(format: "Sample buffers flowing at %.1f fps.", fps))
                frameCount = 0
                lastFrameLogTime = now
            }
#endif
            guard let desc = CMSampleBufferGetFormatDescription(sampleBuffer) else { return }
            let dims = CMVideoFormatDescriptionGetDimensions(desc)
            let interfaceOrientation = preview?.window?.windowScene?.interfaceOrientation
                ?? UIApplication.shared.connectedScenes
                    .compactMap { ($0 as? UIWindowScene)?.interfaceOrientation }
                    .first
            let metadata = CameraFrameMetadata(
                rotationAngle: connection.videoRotationAngle,
                isMirrored: connection.isVideoMirrored,
                interfaceOrientation: interfaceOrientation
            )
            sampleHandler(sampleBuffer, dims, metadata)
        }

        // MARK: Lifecycle / interruptions
        private func addLifecycleObservers() {
            NotificationCenter.default.addObserver(self, selector: #selector(interrupted),
                                                   name: sessionWasInterruptedName, object: session)
            NotificationCenter.default.addObserver(self, selector: #selector(interruptionEnded),
                                                   name: sessionInterruptionEndedName, object: session)
            NotificationCenter.default.addObserver(self, selector: #selector(runtimeError),
                                                   name: sessionRuntimeErrorName, object: session)
            NotificationCenter.default.addObserver(self, selector: #selector(appWillResign),
                                                   name: UIApplication.willResignActiveNotification, object: nil)
            NotificationCenter.default.addObserver(self, selector: #selector(appDidBecomeActive),
                                                   name: UIApplication.didBecomeActiveNotification, object: nil)
        }

        @objc private func interrupted(_ n: Notification) { sessionQueue.async { self.stopSession() } }
        @objc private func interruptionEnded(_ n: Notification) { configureAndStart() }
        @objc private func runtimeError(_ n: Notification) { isConfigured = false; configureAndStart() }
        @objc private func appWillResign(_ n: Notification) { sessionQueue.async { self.stopSession() } }
        @objc private func appDidBecomeActive(_ n: Notification) { configureAndStart() }

#if DEBUG
        private func debugLog(_ message: String) {
            print("[Camera] \(message)")
        }
#endif
    }
}

final class PreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var videoPreviewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
}
