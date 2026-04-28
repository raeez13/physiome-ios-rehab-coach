//
//  PoseWindowBuffer.swift
//  PhysioMe.
//

import Foundation
import Vision
import CoreGraphics

struct PoseJointSample: Equatable {
    let x: CGFloat
    let y: CGFloat
    let confidence: Float
}

struct PoseFrame: Equatable {
    let timestamp: TimeInterval
    let joints: [VNHumanBodyPoseObservation.JointName: PoseJointSample]
}

struct PoseWindow {
    let frames: [PoseFrame]

    static let modelJointOrder: [VNHumanBodyPoseObservation.JointName] = [
        .neck, .root,
        .leftShoulder, .rightShoulder,
        .leftElbow, .rightElbow,
        .leftWrist, .rightWrist,
        .leftHip, .rightHip,
        .leftKnee, .rightKnee,
        .leftAnkle, .rightAnkle
    ]

    private func midpoint(_ a: PoseJointSample?, _ b: PoseJointSample?) -> CGPoint? {
        switch (a, b) {
        case let (.some(pa), .some(pb)):
            return CGPoint(x: (pa.x + pb.x) / 2, y: (pa.y + pb.y) / 2)
        case let (.some(pa), nil):
            return CGPoint(x: pa.x, y: pa.y)
        case let (nil, .some(pb)):
            return CGPoint(x: pb.x, y: pb.y)
        default:
            return nil
        }
    }

    private func reference(for frame: PoseFrame, fallbackScale: Double) -> (center: CGPoint, scale: Double) {
        // Normalizing around the hip/root and torso scale makes a movement window less
        // dependent on where the user stands in the room or how close they are to the
        // camera. Confidence still travels with each joint so missing data is visible.
        let hipsMid = midpoint(frame.joints[.leftHip], frame.joints[.rightHip])
        let shouldersMid = midpoint(frame.joints[.leftShoulder], frame.joints[.rightShoulder])

        let center = hipsMid
            ?? frame.joints[.root].map { CGPoint(x: $0.x, y: $0.y) }
            ?? CGPoint(x: 0.5, y: 0.5)

        let shoulderPoint = shouldersMid
            ?? frame.joints[.neck].map { CGPoint(x: $0.x, y: $0.y) }
            ?? CGPoint(x: center.x, y: center.y - 0.2)

        let torso = hypot(
            Double(shoulderPoint.x - center.x),
            Double(shoulderPoint.y - center.y)
        )
        let safeScale = max(torso, 0.10, fallbackScale)
        return (center, safeScale)
    }

    private func clamp(_ value: Double, lower: Double = -3.0, upper: Double = 3.0) -> Double {
        min(upper, max(lower, value))
    }

    func normalizedFeatureVector(jointOrder: [VNHumanBodyPoseObservation.JointName] = modelJointOrder) -> [Double] {
        guard !frames.isEmpty else { return [] }

        var features: [Double] = []
        features.reserveCapacity(frames.count * jointOrder.count * 3)

        var lastScale = 0.35
        for frame in frames {
            let ref = reference(for: frame, fallbackScale: lastScale)
            lastScale = ref.scale

            for joint in jointOrder {
                guard let sample = frame.joints[joint] else {
                    features.append(0)
                    features.append(0)
                    features.append(0)
                    continue
                }

                let nx = clamp(Double(sample.x - ref.center.x) / ref.scale)
                let ny = clamp(Double(sample.y - ref.center.y) / ref.scale)
                let conf = clamp(Double(sample.confidence), lower: 0, upper: 1)

                features.append(nx)
                features.append(ny)
                features.append(conf)
            }
        }
        return features
    }

    // Feature names align with the lightweight placeholder StruggleClassifier model.
    // The richer Python GRU export uses a different pose_sequence contract, so this
    // summary path is deliberately conservative until the runtime contracts are aligned.
    func summaryFeatures() -> [String: Double] {
        guard !frames.isEmpty else {
            return [
                "mean_confidence": 0,
                "missing_ratio": 1,
                "motion_energy": 0,
                "torso_stability": 0,
                "joint_coverage": 0
            ]
        }

        var totalConfidence = 0.0
        var presentCount = 0.0
        var missingCount = 0.0
        var totalExpected = 0.0
        var scales: [Double] = []
        var normalizedFrames: [[VNHumanBodyPoseObservation.JointName: CGPoint]] = []

        var fallbackScale = 0.35
        for frame in frames {
            let ref = reference(for: frame, fallbackScale: fallbackScale)
            fallbackScale = ref.scale
            scales.append(ref.scale)

            var normalizedForFrame: [VNHumanBodyPoseObservation.JointName: CGPoint] = [:]

            for joint in Self.modelJointOrder {
                totalExpected += 1
                guard let sample = frame.joints[joint] else {
                    missingCount += 1
                    continue
                }

                presentCount += 1
                totalConfidence += Double(sample.confidence)
                let nx = clamp(Double(sample.x - ref.center.x) / ref.scale)
                let ny = clamp(Double(sample.y - ref.center.y) / ref.scale)
                normalizedForFrame[joint] = CGPoint(x: nx, y: ny)
            }

            normalizedFrames.append(normalizedForFrame)
        }

        var motionEnergy = 0.0
        var motionSamples = 0.0
        if normalizedFrames.count >= 2 {
            for idx in 1..<normalizedFrames.count {
                let previous = normalizedFrames[idx - 1]
                let current = normalizedFrames[idx]
                for joint in Self.modelJointOrder {
                    guard let p0 = previous[joint], let p1 = current[joint] else { continue }
                    motionEnergy += hypot(Double(p1.x - p0.x), Double(p1.y - p0.y))
                    motionSamples += 1
                }
            }
        }

        let meanConfidence = presentCount > 0 ? totalConfidence / presentCount : 0
        let missingRatio = totalExpected > 0 ? missingCount / totalExpected : 1
        let averageMotion = motionSamples > 0 ? motionEnergy / motionSamples : 0

        let meanScale = scales.reduce(0, +) / Double(max(scales.count, 1))
        let variance = scales.reduce(0.0) { partial, value in
            let diff = value - meanScale
            return partial + (diff * diff)
        } / Double(max(scales.count, 1))
        let torsoStability = sqrt(variance)

        return [
            "mean_confidence": meanConfidence,
            "missing_ratio": missingRatio,
            "motion_energy": averageMotion,
            "torso_stability": torsoStability,
            "joint_coverage": max(0, 1 - missingRatio)
        ]
    }
}

final class PoseWindowBuffer {
    let maxFrames: Int
    let targetFPS: Double
    let minFramesForInference: Int

    private(set) var frames: [PoseFrame] = []
    private var lastAcceptedTimestamp: TimeInterval?

    init(windowSizeFrames: Int = 60, targetFPS: Double = 15, minFramesForInference: Int = 30) {
        self.maxFrames = max(1, windowSizeFrames)
        self.targetFPS = max(1, targetFPS)
        self.minFramesForInference = max(1, minFramesForInference)
    }

    var sampleInterval: TimeInterval {
        1.0 / targetFPS
    }

    var frameCount: Int {
        frames.count
    }

    var hasEnoughFrames: Bool {
        frameCount >= minFramesForInference
    }

    func reset() {
        frames.removeAll(keepingCapacity: true)
        lastAcceptedTimestamp = nil
    }

    func append(timestamp: TimeInterval, joints: [VNHumanBodyPoseObservation.JointName: PoseJointSample]) {
        if let lastTimestamp = lastAcceptedTimestamp, (timestamp - lastTimestamp) < sampleInterval {
            return
        }
        lastAcceptedTimestamp = timestamp

        frames.append(PoseFrame(timestamp: timestamp, joints: joints))

        if frames.count > maxFrames {
            frames.removeFirst(frames.count - maxFrames)
        }
    }

    func makeWindow() -> PoseWindow? {
        guard !frames.isEmpty else { return nil }
        return PoseWindow(frames: frames)
    }
}
