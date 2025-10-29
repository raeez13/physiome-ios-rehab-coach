//
//  PoseViewModel.swift
//  PhysioMe
//
//  Created by Raeez Jaldin on 29/10/2025.
//

import Foundation
import AVFoundation
import Vision
import CoreGraphics
import SwiftUI

final class PoseViewModel: ObservableObject {
    @Published var currentPoints: [VNHumanBodyPoseObservation.JointName: CGPoint] = [:]
    @Published var previewSize: CGSize = .zero
    @Published var displayAngle: CGFloat = 0
    @Published var hint: String = "Raise your right arm to shoulder height"

    private let request = VNDetectHumanBodyPoseRequest()

    func start() {}
    func stop() {}

    func handleSampleBuffer(_ sb: CMSampleBuffer, _ dims: CMVideoDimensions) {
        DispatchQueue.main.async { self.previewSize = CGSize(width: Int(dims.width), height: Int(dims.height)) }
        guard let pb = CMSampleBufferGetImageBuffer(sb) else { return }
        let handler = VNImageRequestHandler(cvPixelBuffer: pb, orientation: .leftMirrored) // front cam
        do {
            try handler.perform([request])
            guard let obs = request.results?.first as? VNHumanBodyPoseObservation else { return }
            process(observation: obs)
        } catch { /* ignore frame */ }
    }

    private func process(observation: VNHumanBodyPoseObservation) {
        guard let pts = try? observation.recognizedPoints(.all) else { return }

        func xy(_ j: VNHumanBodyPoseObservation.JointName) -> CGPoint? {
            guard let p = pts[j], p.confidence > 0.3 else { return nil }
            let x = CGFloat(p.x) * previewSize.width
            let y = (1 - CGFloat(p.y)) * previewSize.height // Vision origin bottom-left
            return CGPoint(x: x, y: y)
        }

        guard
            let shoulder = xy(.rightShoulder),
            let elbow    = xy(.rightElbow),
            let wrist    = xy(.rightWrist),
            let hip      = xy(.rightHip)
        else { return }

        let angle = AngleMath.angleAt(b: shoulder, a: hip, c: wrist) // shoulder flexion approx
        DispatchQueue.main.async {
            self.displayAngle = angle
            self.currentPoints = [
                .rightShoulder: shoulder, .rightElbow: elbow, .rightWrist: wrist, .rightHip: hip
            ]
            self.hint = angle >= 80 ? "Nice! Hold briefly" : "Raise a little higher"
        }
    }
}
