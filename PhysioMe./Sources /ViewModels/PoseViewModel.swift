//
//  PoseViewModel.swift
//  PhysioMe
//
//  Created by Raeez Jaldin on 29/10/2025.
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

// MARK: - Exercise configuration

struct RepConfig {
    var upThreshold: CGFloat        // angle above this = "top" of rep
    var downThreshold: CGFloat      // angle below this = "bottom" of rep
    var targetPeakAngle: CGFloat    // ideal peak range
    var minDuration: CFTimeInterval // too fast if below this
    var maxDuration: CFTimeInterval // too slow if above this
}

struct ExerciseProfile {
    let name: String
    let joints: (VNHumanBodyPoseObservation.JointName, // a
                 VNHumanBodyPoseObservation.JointName, // b (vertex)
                 VNHumanBodyPoseObservation.JointName) // c
    let lowHint: String
    let highHint: String
    let config: RepConfig
}

extension Exercise {
    var profile: ExerciseProfile {
        switch self {
        case .shoulderRaise:
            // Use elbow instead of wrist for more stable shoulder angle
            return ExerciseProfile(
                name: "Shoulder Raise",
                joints: (.rightHip, .rightShoulder, .rightElbow),
                lowHint: "Gently lift your right arm towards shoulder height.",
                highHint: "Great, hold your arm steady for a moment.",
                config: RepConfig(
                    upThreshold: 110,   // arm roughly at or above shoulder
                    downThreshold: 60,  // arm lowered
                    targetPeakAngle: 130,
                    minDuration: 0.4,
                    maxDuration: 2.0
                )
            )

        case .sitToStand:
            // Knee angle: hip - knee - ankle
            return ExerciseProfile(
                name: "Sit-to-Stand",
                joints: (.rightHip, .rightKnee, .rightAnkle),
                lowHint: "Lean slightly forward and prepare to stand.",
                highHint: "Nice stand. Stay tall, then sit back with control.",
                config: RepConfig(
                    upThreshold: 150,   // standing tall
                    downThreshold: 100, // sitting-ish
                    targetPeakAngle: 160,
                    minDuration: 0.8,
                    maxDuration: 3.0
                )
            )

        case .heelRaise:
            // Reuse knee angle for now as a simple proxy
            return ExerciseProfile(
                name: "Heel Raise",
                joints: (.rightHip, .rightKnee, .rightAnkle),
                lowHint: "Rise up through your toes in a smooth lift.",
                highHint: "Good height. Hold the lift for a moment.",
                config: RepConfig(
                    upThreshold: 140,
                    downThreshold: 100,
                    targetPeakAngle: 150,
                    minDuration: 0.4,
                    maxDuration: 2.0
                )
            )
        }
    }
}

// MARK: - Rep analysis

struct RepMetrics {
    let duration: CFTimeInterval
    let peakAngle: CGFloat
    let score: Int           // 0–100
    let label: String        // text explanation
}

final class RepAnalyzer {
    private var config: RepConfig

    var onRepCompleted: ((RepMetrics) -> Void)?

    private var inRep = false
    private var startTime: CFTimeInterval = 0
    private var peakAngle: CGFloat = 0

    init(config: RepConfig) {
        self.config = config
    }

    func updateConfig(_ newConfig: RepConfig) {
        config = newConfig
        reset()
    }

    func reset() {
        inRep = false
        startTime = 0
        peakAngle = 0
    }

    func addSample(angle: CGFloat, time: CFTimeInterval) {
        // rep = move from "bottom" (angle low) to "top"
        if !inRep {
            if angle <= config.downThreshold {
                inRep = true
                startTime = time
                peakAngle = angle
            }
            return
        }

        // In rep: track peak
        peakAngle = max(peakAngle, angle)

        // Finish when we reach the "top" zone
        if angle >= config.upThreshold {
            let duration = time - startTime
            let metrics = scoreRep(peakAngle: peakAngle, duration: duration)
            inRep = false
            onRepCompleted?(metrics)
        }
    }

    private func scoreRep(peakAngle: CGFloat,
                          duration: CFTimeInterval) -> RepMetrics {
        var score = 100
        var parts: [String] = []

        // Range / peak angle
        let target = config.targetPeakAngle
        if peakAngle < target - 20 {
            score -= 40
            parts.append("Try lifting a bit higher next time.")
        } else if peakAngle < target - 5 {
            score -= 15
            parts.append("You’re very close to the ideal height.")
        } else {
            parts.append("Great range of motion.")
        }

        // Speed
        if duration < config.minDuration {
            score -= 15
            parts.append("Slow the movement down slightly.")
        } else if duration > config.maxDuration {
            score -= 10
            parts.append("You can move a little more smoothly.")
        }

        if parts.isEmpty {
            parts.append("Good rep.")
        }

        score = max(0, min(100, score))
        let label = parts.joined(separator: " ")

        return RepMetrics(
            duration: duration,
            peakAngle: peakAngle,
            score: score,
            label: label
        )
    }
}

// MARK: - Movement phase for sequence steps

enum MovementPhase: String {
    case start      // arm down / neutral
    case raising    // moving up
    case holding    // at top
    case lowering   // moving back down
}

// MARK: - View model

final class PoseViewModel: ObservableObject {

    // MARK: - View state

    // Points are NORMALIZED [0,1] with y downwards for SwiftUI geometry
    @Published var currentPoints: [VNHumanBodyPoseObservation.JointName: CGPoint] = [:]
    @Published var previewSize: CGSize = .zero
    @Published var displayAngle: CGFloat = 0
    @Published var hint: String = "Gently lift your right arm towards shoulder height."

    @Published var isSessionActive = false
    @Published var voiceOn = true
    @Published var reps: Int = 0
    @Published var targetReps: Int = 10
    @Published var angleProgress: Double = 0
    @Published var exercise: Exercise = .shoulderRaise

    @Published var movementPhase: MovementPhase = .start

    private var sessionStart: Date?
    @Published var sessionTimeString: String = "00:00"
    private var timer: Timer?

    @Published var lastRepScore: Int = 0

    // MARK: - Vision

    private let request = VNDetectHumanBodyPoseRequest()

    // Analysis
    private let repAnalyzer: RepAnalyzer

    private var activeProfile: ExerciseProfile {
        exercise.profile
    }

    // Speech throttling
    private var lastSpokenTime: CFTimeInterval = 0
    private let speechCooldown: CFTimeInterval = 1.5

    // Movement tracking
    private var lastAngle: CGFloat = 0

    // MARK: - Coaching phrase banks

    private let excellentPhrases = [
        "That looked really strong. Keep going like this.",
        "Nice control and range. You’re doing really well.",
        "Great rep. Your form is looking solid."
    ]

    private let goodPhrases = [
        "Good work. Stay steady and keep your breathing relaxed.",
        "Nice rep. Focus on repeating the same smooth movement.",
        "You’re on track. Keep your shoulders relaxed and controlled."
    ]

    private let okayPhrases = [
        "Nice effort. Next rep, focus on moving a little more smoothly.",
        "You’re doing fine. Try to keep the motion steady and controlled.",
        "Good attempt. Let’s make the next rep a touch more even."
    ]

    private let correctionPhrases = [
        "It’s okay. Slow it down and lift a little higher on the next rep.",
        "Don’t rush. Focus on control first, height second.",
        "Take your time. Small adjustments each rep will add up."
    ]

    // MARK: - Init

    init() {
        repAnalyzer = RepAnalyzer(config: Exercise.shoulderRaise.profile.config)
        setupRepAnalyzer()
        hint = Exercise.shoulderRaise.profile.lowHint
    }

    private func setupRepAnalyzer() {
        repAnalyzer.onRepCompleted = { [weak self] rep in
            guard let self = self else { return }

            DispatchQueue.main.async {
                self.reps += 1
                self.lastRepScore = rep.score
                self.hint = rep.label
            }

            self.provideVoiceFeedback(for: rep)
        }
    }

    // MARK: - Session controls

    func startSession() {
        isSessionActive = true
        reps = 0
        lastRepScore = 0
        movementPhase = .start
        lastAngle = 0
        repAnalyzer.reset()
        sessionStart = Date()
        startTimer()

        let intro = "Let’s begin your \(activeProfile.name). Move at a pace that feels comfortable, and focus on smooth, controlled movement."
        speak(intro)
    }

    func stopSession() {
        isSessionActive = false
        stopTimer()
        repAnalyzer.reset()

        let outro = "Session paused. Take a breath, have a quick rest, and continue when you feel ready."
        speak(outro)
    }

    func resetSession() {
        reps = 0
        lastRepScore = 0
        movementPhase = .start
        lastAngle = 0
        sessionStart = isSessionActive ? Date() : nil
        repAnalyzer.reset()
    }

    func toggleVoice() {
        voiceOn.toggle()
    }

    func setExercise(_ ex: Exercise) {
        exercise = ex
        repAnalyzer.updateConfig(ex.profile.config)
        hint = ex.profile.lowHint
        resetSession()

        let message = "We’re switching to \(ex.profile.name). Take a moment to get into a comfortable starting position."
        speak(message)
    }

    private func startTimer() {
        stopTimer()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self, let start = self.sessionStart else { return }
            let sec = Int(Date().timeIntervalSince(start))
            self.sessionTimeString = String(format: "%02d:%02d", sec / 60, sec % 60)
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }

    // MARK: - Frame entry from camera

    func handleSampleBuffer(_ sampleBuffer: CMSampleBuffer, _ dims: CMVideoDimensions) {
        DispatchQueue.main.async {
            self.previewSize = CGSize(width: Int(dims.width), height: Int(dims.height))
        }
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        let handler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up)
        do {
            try handler.perform([request])
            guard let obs = request.results?.first as? VNHumanBodyPoseObservation else { return }
            process(observation: obs)
        } catch {
            // ignore frame on error
        }
    }

    // MARK: - Process Vision results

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
            if let p = points[j], p.confidence > 0.05 {
                normalized[j] = CGPoint(x: CGFloat(p.x), y: 1 - CGFloat(p.y))
            }
        }

        let profile = activeProfile
        var angle: CGFloat = displayAngle

        if let a = normalized[profile.joints.0],
           let b = normalized[profile.joints.1],
           let c = normalized[profile.joints.2] {

            func px(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x * 1000, y: p.y * 1000) }
            angle = AngleMath.angleAt(b: px(b), a: px(a), c: px(c))
        }

        DispatchQueue.main.async {
            self.currentPoints = normalized
            self.displayAngle = angle

            let target = max(10, profile.config.targetPeakAngle)
            self.angleProgress = max(0, min(1, Double(angle / target)))

            if angle >= profile.config.upThreshold {
                self.hint = profile.highHint
            } else {
                self.hint = profile.lowHint
            }

            self.updateMovementPhase(angle: angle, config: profile.config)
        }

        if isSessionActive {
            let t = CACurrentMediaTime()
            repAnalyzer.addSample(angle: angle, time: t)
        }
    }

    private func updateMovementPhase(angle: CGFloat, config: RepConfig) {
        let up = config.upThreshold
        let down = config.downThreshold

        let increasing = angle > lastAngle + 2
        let decreasing = angle < lastAngle - 2

        var next = movementPhase

        if !isSessionActive {
            next = .start
        } else if angle < down {
            next = .start
        } else if angle >= up - 5 {
            next = .holding
        } else {
            if increasing {
                next = .raising
            } else if decreasing {
                next = .lowering
            }
        }

        movementPhase = next
        lastAngle = angle
    }

    // MARK: - Voice feedback

    private func provideVoiceFeedback(for rep: RepMetrics) {
        guard voiceOn else { return }

        let repNumber = reps + 1
        let basePrefix: String

        if repNumber == 1 {
            basePrefix = "That was your first rep. "
        } else if repNumber <= 5 {
            basePrefix = "That was rep \(repNumber). "
        } else {
            basePrefix = "Rep \(repNumber) done. "
        }

        let phrase: String
        switch rep.score {
        case 90...100:
            phrase = basePrefix + (excellentPhrases.randomElement() ?? "Great rep.")
        case 70..<90:
            phrase = basePrefix + (goodPhrases.randomElement() ?? "Nice rep.")
        case 50..<70:
            phrase = basePrefix + (okayPhrases.randomElement() ?? "Nice effort.")
        default:
            phrase = basePrefix + (correctionPhrases.randomElement() ?? "Take it a little slower and focus on control.")
        }

        speak(phrase)
    }

    private func speak(_ text: String) {
        guard voiceOn else { return }

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.isEmpty == false else { return }

        let now = CACurrentMediaTime()
        if now - lastSpokenTime < speechCooldown { return }
        lastSpokenTime = now

        OpenAIVoiceService.shared.speak(trimmed)
    }
}
