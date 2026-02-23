//
//  CameraView.swift
//  PhysioMe
//
//  Created by Raeez Jaldin on 29/10/2025.
//

import SwiftUI
import AVFoundation

struct CameraView: UIViewRepresentable {
    let sampleHandler: (CMSampleBuffer, CMVideoDimensions) -> Void

    func makeUIView(context: Context) -> PreviewView {
        let v = PreviewView()
        context.coordinator.attach(preview: v)
        context.coordinator.startIfAuthorized()
        return v
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(sampleHandler: sampleHandler) }

    final class Coordinator: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
        private let session = AVCaptureSession()
        private let sessionQueue = DispatchQueue(label: "camera.session.queue")
        private let output = AVCaptureVideoDataOutput()
        private let frameQueue = DispatchQueue(label: "camera.frames.queue")
        private weak var preview: PreviewView?

        private let sampleHandler: (CMSampleBuffer, CMVideoDimensions) -> Void
        private var authorized = false
        private var isConfigured = false
        private var isRunning = false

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

        init(sampleHandler: @escaping (CMSampleBuffer, CMVideoDimensions) -> Void) {
            self.sampleHandler = sampleHandler
            super.init()
            addLifecycleObservers()
        }

        deinit { NotificationCenter.default.removeObserver(self) }
        func attach(preview: PreviewView) { self.preview = preview }

        // MARK: Authorization
        func startIfAuthorized() {
            switch AVCaptureDevice.authorizationStatus(for: .video) {
            case .authorized:
                authorized = true; configureAndStart()
            case .notDetermined:
                AVCaptureDevice.requestAccess(for: .video) { [weak self] ok in
                    DispatchQueue.main.async { self?.authorized = ok; self?.configureAndStart() }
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
            session.addInput(input)

            // Ensure we stay at minimum zoom so users are not unintentionally cropped.
            if device.isRampingVideoZoom == false {
                do {
                    try device.lockForConfiguration()
                    let minZoom = max(device.minAvailableVideoZoomFactor, 1.0)
                    device.videoZoomFactor = minZoom
                    device.unlockForConfiguration()
                } catch {
                    print("⚠️ Could not set min zoom: \(error)")
                }
            }

            // Output
            output.setSampleBufferDelegate(self, queue: frameQueue)
            output.alwaysDiscardsLateVideoFrames = true
            if session.canAddOutput(output) { session.addOutput(output) }

            // Preview layer: landscape & NON-mirrored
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
        }

        private func startSession() {
            guard !isRunning else { return }
            session.startRunning()
            isRunning = true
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
            // Keep asserting rotation + NO MIRROR
            if connection.isVideoRotationAngleSupported(0) { connection.videoRotationAngle = 0 }
            if connection.isVideoMirroringSupported {
                connection.automaticallyAdjustsVideoMirroring = false
                connection.isVideoMirrored = false
            }

            guard let desc = CMSampleBufferGetFormatDescription(sampleBuffer) else { return }
            let dims = CMVideoFormatDescriptionGetDimensions(desc)
            sampleHandler(sampleBuffer, dims)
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
    }
}

final class PreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var videoPreviewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
}
