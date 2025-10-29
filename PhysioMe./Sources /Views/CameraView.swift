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
        let view = PreviewView()
        context.coordinator.configure(preview: view)
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(sampleHandler: sampleHandler)
    }

    final class Coordinator: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
        private let session = AVCaptureSession()
        private let output = AVCaptureVideoDataOutput()
        private let queue = DispatchQueue(label: "camera.queue")
        private let sampleHandler: (CMSampleBuffer, CMVideoDimensions) -> Void
        private weak var preview: PreviewView?

        init(sampleHandler: @escaping (CMSampleBuffer, CMVideoDimensions) -> Void) {
            self.sampleHandler = sampleHandler
        }

        func configure(preview: PreviewView) {
            self.preview = preview

            session.beginConfiguration()
            session.sessionPreset = .hd1280x720

            // Use front camera for self-view
            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera,
                                                       for: .video,
                                                       position: .front),
                  let input = try? AVCaptureDeviceInput(device: device),
                  session.canAddInput(input) else {
                return
            }
            session.addInput(input)

            output.setSampleBufferDelegate(self, queue: queue)
            output.alwaysDiscardsLateVideoFrames = true
            if session.canAddOutput(output) { session.addOutput(output) }

            preview.videoPreviewLayer.session = session
            preview.videoPreviewLayer.videoGravity = .resizeAspectFill

            session.commitConfiguration()
            session.startRunning()
        }

        func captureOutput(_ output: AVCaptureOutput,
                           didOutput sampleBuffer: CMSampleBuffer,
                           from connection: AVCaptureConnection) {
            guard let desc = CMSampleBufferGetFormatDescription(sampleBuffer) else { return }
            let dims = CMVideoFormatDescriptionGetDimensions(desc)
            sampleHandler(sampleBuffer, dims)
        }
    }
}

final class PreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var videoPreviewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
}
