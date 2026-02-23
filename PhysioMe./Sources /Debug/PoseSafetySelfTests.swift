//
//  PoseSafetySelfTests.swift
//  PhysioMe.
//

#if DEBUG
import Foundation
import Vision

enum PoseSafetySelfTests {
    private static var didRun = false

    static func runOnce() {
        guard !didRun else { return }
        didRun = true

        testPoseWindowBufferPushPopAndDownsample()
        testHysteresisPolicySustainedTriggerAndClear()
        testRepCountStabilityAfterPauseResume()
    }

    private static func testPoseWindowBufferPushPopAndDownsample() {
        let buffer = PoseWindowBuffer(windowSizeFrames: 3, targetFPS: 15, minFramesForInference: 2)

        let joints: [VNHumanBodyPoseObservation.JointName: PoseJointSample] = [
            .root: PoseJointSample(x: 0.5, y: 0.5, confidence: 0.9),
            .neck: PoseJointSample(x: 0.5, y: 0.3, confidence: 0.9),
            .leftHip: PoseJointSample(x: 0.45, y: 0.55, confidence: 0.9),
            .rightHip: PoseJointSample(x: 0.55, y: 0.55, confidence: 0.9)
        ]

        buffer.append(timestamp: 0.00, joints: joints)
        buffer.append(timestamp: 0.02, joints: joints) // skipped by downsample
        buffer.append(timestamp: 0.08, joints: joints)
        buffer.append(timestamp: 0.16, joints: joints)
        buffer.append(timestamp: 0.24, joints: joints)

        assert(buffer.frameCount == 3, "PoseWindowBuffer should keep only max window frames.")
        assert(buffer.hasEnoughFrames, "PoseWindowBuffer should report enough frames at threshold.")
        assert(buffer.makeWindow()?.frames.count == 3, "PoseWindow should expose the expected frame count.")
    }

    private static func testHysteresisPolicySustainedTriggerAndClear() {
        var policy = StruggleHysteresisPolicy()

        _ = policy.consume(
            prediction: StrugglePrediction(label: .unsafe, confidence: 0.92, riskType: nil, source: .model),
            timestamp: 0.0
        )

        let shouldPause = policy.consume(
            prediction: StrugglePrediction(label: .unsafe, confidence: 0.91, riskType: nil, source: .model),
            timestamp: 1.6
        )
        if case let .triggerPause(label, sustainedDuration)? = shouldPause {
            assert(label == .unsafe, "Unsafe sustained signal should trigger unsafe pause.")
            assert(sustainedDuration >= 1.5, "Unsafe pause should only trigger after sustained threshold.")
        } else {
            assertionFailure("Unsafe sustained signal should trigger pause.")
        }

        _ = policy.consume(
            prediction: StrugglePrediction(label: .ok, confidence: 0.8, riskType: nil, source: .model),
            timestamp: 2.6
        )
        let shouldClear = policy.consume(
            prediction: StrugglePrediction(label: .ok, confidence: 0.82, riskType: nil, source: .model),
            timestamp: 4.7
        )
        assert(shouldClear == .clearPause, "Sustained OK signal should clear paused state.")
    }

    private static func testRepCountStabilityAfterPauseResume() {
        var gate = RepResumeGate()
        var reps = 0

        func countRepIfAllowed(at timestamp: CFTimeInterval) {
            if gate.allows(sampleAt: timestamp) {
                reps += 1
            }
        }

        countRepIfAllowed(at: 0.1)
        countRepIfAllowed(at: 0.9)
        countRepIfAllowed(at: 1.6)
        assert(reps == 3, "Baseline rep count should be 3 before pause.")

        gate.arm(after: 2.0, grace: 0.4)
        countRepIfAllowed(at: 2.1) // should be ignored immediately after resume
        countRepIfAllowed(at: 2.5)
        countRepIfAllowed(at: 3.0)

        assert(reps == 5, "Rep counting should resume without double-counting after pause.")
    }
}
#endif
