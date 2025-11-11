//
//  PoseViewModel.swift
//  PhysioMe
//
//  Created by Raeez Jaldin on 29/10/2025.
//

//
//  PoseViewModel.swift
//
import Foundation
import SwiftUI
import AVFoundation
import Vision
import CoreGraphics

// MARK: - Exercises for the UI
enum Exercise: CaseIterable {
    case shoulderRaise, sitToStand, heelRaise

    var displayName: String {
        switch self {
        case .shoulderRaise: return "Shoulder Raise"
        case .sitToStand:    return "Sit-to-Stand"
        case .heelRaise:     return "Heel Raise"
        }
    }
}

final class PoseViewModel: ObservableObject {

    // MARK: - View state
    // Points are NORMALIZED [0,1] with y downwards for SwiftUI geometry
    @Published var currentPoints: [VNHumanBodyPoseObservation.JointName: CGPoint] = [:]
    @Published var previewSize: CGSize = .zero
    @Published var displayAngle: CGFloat = 0
    @Published var hint: String = "Raise your right arm to shoulder height"

    @Published var isSessionActive = false
    @Published var voiceOn = true
    @Published var reps: Int = 0
    @Published var targetReps: Int = 10
    @Published var angleProgress: Double = 0
    @Published var exercise: Exercise = .shoulderRaise

    private var sessionStart: Date?
    @Published var sessionTimeString: String = "00:00"
    private var timer: Timer?

    // MARK: - Vision
    private let request = VNDetectHumanBodyPoseRequest()

    // Rep state
    private enum Phase { case down, up }
    private var phase: Phase = .down
    private let upThreshold: CGFloat = 80
    private let downThreshold: CGFloat = 40
    private var goodFrames = 0
    private var badFrames  = 0
    private let holdFramesNeeded = 3

    func start() {}
    func stop() {}

    // MARK: - Session controls
    func startSession() {
        isSessionActive = true
        reps = 0
        sessionStart = Date()
        startTimer()
    }
    func stopSession() {
        isSessionActive = false
        stopTimer()
    }
    func resetSession() {
        reps = 0
        sessionStart = isSessionActive ? Date() : nil
    }
    func toggleVoice() { voiceOn.toggle() }
    func setExercise(_ ex: Exercise) { exercise = ex }

    private func startTimer() {
        stopTimer()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self, let start = self.sessionStart else { return }
            let sec = Int(Date().timeIntervalSince(start))
            self.sessionTimeString = String(format: "%02d:%02d", sec/60, sec%60)
        }
    }
    private func stopTimer() { timer?.invalidate(); timer = nil }

    // MARK: - Frame entry from camera
    func handleSampleBuffer(_ sampleBuffer: CMSampleBuffer, _ dims: CMVideoDimensions) {
        DispatchQueue.main.async {
            self.previewSize = CGSize(width: Int(dims.width), height: Int(dims.height))
        }
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        // Non-mirrored preview -> Vision orientation is .up
        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up)
        do {
            try handler.perform([request])
            guard let obs = request.results?.first as? VNHumanBodyPoseObservation else { return }
            process(observation: obs)
        } catch { /* ignore frame */ }
    }

    // MARK: - Process Vision results (full body, normalized)
    private func process(observation: VNHumanBodyPoseObservation) {
        guard let points = try? observation.recognizedPoints(.all) else { return }

        let allJoints: [VNHumanBodyPoseObservation.JointName] = [
            .root, .neck,
            .nose, .leftEye, .rightEye, .leftEar, .rightEar,
            .leftShoulder, .rightShoulder, .leftElbow, .rightElbow, .leftWrist, .rightWrist,
            .leftHip, .rightHip, .leftKnee, .rightKnee, .leftAnkle, .rightAnkle
        ]

        var normalized: [VNHumanBodyPoseObservation.JointName: CGPoint] = [:]
        for j in allJoints {
            if let p = points[j], p.confidence > 0.15 {
                normalized[j] = CGPoint(x: CGFloat(p.x), y: 1 - CGFloat(p.y))
            }
        }

        // Shoulder-raise angle (right side) if available
        var angle: CGFloat = displayAngle
        if let shoulder = normalized[.rightShoulder],
           let wrist    = normalized[.rightWrist],
           let hip      = normalized[.rightHip] {

            func px(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x * 1000, y: p.y * 1000) }
            angle = angleAt(b: px(shoulder), a: px(hip), c: px(wrist))
        }

        DispatchQueue.main.async {
            self.currentPoints = normalized
            self.displayAngle = angle
            self.angleProgress = max(0, min(1, Double(angle) / 100.0))
            self.hint = angle >= self.upThreshold ? "Nice! Hold briefly" : "Raise a little higher"
        }

        // Rep counting with hysteresis
        if angle >= upThreshold {
            goodFrames += 1; badFrames = 0
            if phase == .down, goodFrames >= holdFramesNeeded {
                phase = .up
                DispatchQueue.main.async { self.reps += 1 }
            }
        } else if angle <= downThreshold {
            badFrames += 1; goodFrames = 0
            if phase == .up, badFrames >= holdFramesNeeded { phase = .down }
        }
    }

    // Angle at point b formed by segments b->a and b->c (degrees)
    private func angleAt(b: CGPoint, a: CGPoint, c: CGPoint) -> CGFloat {
        let v1 = CGVector(dx: a.x - b.x, dy: a.y - b.y)
        let v2 = CGVector(dx: c.x - b.x, dy: c.y - b.y)
        let dot = v1.dx*v2.dx + v1.dy*v2.dy
        let m1 = sqrt(v1.dx*v1.dx + v1.dy*v1.dy)
        let m2 = sqrt(v2.dx*v2.dx + v2.dy*v2.dy)
        guard m1 > 0, m2 > 0 else { return 0 }
        let cosang = max(-1, min(1, dot / (m1*m2)))
        return CGFloat(acos(cosang) * 180 / .pi)
    }
}
