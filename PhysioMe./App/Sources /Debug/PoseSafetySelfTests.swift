//
//  PoseSafetySelfTests.swift
//  PhysioMe.
//

#if DEBUG
import Foundation
import Vision

enum PoseSafetySelfTests {
    private static var didRun = false
    private static var lastResult: Bool?
    private static var failures: [String] = []

    private static func assert(
        _ condition: @autoclosure () -> Bool,
        _ message: @autoclosure () -> String,
        file: StaticString = #fileID,
        line: UInt = #line
    ) {
        guard !condition() else { return }

        let failure = "\(file):\(line) \(message())"
        failures.append(failure)
        print("[PoseSafetySelfTests] FAIL \(failure)")
    }

    private static func assertionFailure(
        _ message: @autoclosure () -> String,
        file: StaticString = #fileID,
        line: UInt = #line
    ) {
        assert(false, message(), file: file, line: line)
    }

    private static func feedSamples(
        _ samples: [CGFloat],
        to analyzer: RepAnalyzer,
        step: CFTimeInterval
    ) {
        for (index, sample) in samples.enumerated() {
            analyzer.addSample(angle: sample, time: CFTimeInterval(index) * step)
        }
    }

    @discardableResult
    static func runOnce() -> Bool {
        guard !didRun else { return lastResult ?? true }
        didRun = true
        failures.removeAll()

        print("[PoseSafetySelfTests] Running DEBUG diagnostics.")

        testPoseWindowBufferPushPopAndDownsample()
        testHysteresisPolicySustainedTriggerAndClear()
        testRepCountStabilityAfterPauseResume()
        testOpenPalmRecognitionForExtendedFingers()
        testPalmHoldCompletesAfterRequiredDuration()
        testPalmGestureCancelsWhenConfidenceDrops()
        testPalmGestureCancelsWhenMotionIsUnstable()
        testManualPauseStillWorks()
        testPalmOverlayVisibilityFollowsState()
        testDeepSquatRepCompletesAfterReturnToStand()
        testNoFalsePositiveRepDuringIdleDeepSquat()
        testDeepSquatStateAndWarningDetection()
        testDeepSquatDepthUsesStandingBaseline()
        testDeepSquatPresenceGateAllowsLowerBodyTracking()
        testASLRRepCompletesAfterControlledLower()
        testASLRSideDetectionAndKneeWarning()
        testASLRAnalysisUsesNeckFallbackWhenShoulderMissing()
        testASLRWeakTrackingReturnsNoAnalysis()

        let passed = failures.isEmpty
        lastResult = passed

        if passed {
            print("[PoseSafetySelfTests] All DEBUG diagnostics passed.")
        } else {
            print("[PoseSafetySelfTests] Completed with \(failures.count) failure(s). App startup continues.")
            failures.forEach { print("[PoseSafetySelfTests] \($0)") }
        }

        return passed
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
        buffer.append(timestamp: 0.02, joints: joints)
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
        countRepIfAllowed(at: 2.1)
        countRepIfAllowed(at: 2.5)
        countRepIfAllowed(at: 3.0)

        assert(reps == 5, "Rep counting should resume without double-counting after pause.")
    }

    private static func testOpenPalmRecognitionForExtendedFingers() {
        let evaluation = PoseViewModel.debugEvaluateOpenPalm(snapshot: makePalmSnapshot())
        assert(evaluation.isOpenPalm, "Open palm snapshot should be recognized.")
        assert(evaluation.center != nil, "Open palm should produce a palm center.")
    }

    private static func testPalmHoldCompletesAfterRequiredDuration() {
        let poseVM = PoseViewModel()
        let evaluation = PoseViewModel.debugEvaluateOpenPalm(snapshot: makePalmSnapshot())

        poseVM.debugConfigurePalmPauseTestSession()
        poseVM.debugConsumePalmEvaluation(evaluation, timestamp: 0.0)
        poseVM.debugConsumePalmEvaluation(evaluation, timestamp: 0.6)
        assert(poseVM.isSessionActive, "Gesture hold should not pause before the hold duration finishes.")

        poseVM.debugConsumePalmEvaluation(evaluation, timestamp: 1.21)
        assert(!poseVM.isSessionActive, "Gesture hold should pause the session once it completes.")
        assert(poseVM.debugInteractionEventTypes.filter { $0 == .gesturePauseConfirmed }.count == 1, "Successful hold should confirm once.")
        assert(poseVM.debugInteractionEventTypes.filter { $0 == .sessionPaused }.count == 1, "Successful gesture hold should log one session pause.")
    }

    private static func testPalmGestureCancelsWhenConfidenceDrops() {
        let poseVM = PoseViewModel()
        let valid = PoseViewModel.debugEvaluateOpenPalm(snapshot: makePalmSnapshot())
        let lowConfidence = PoseViewModel.debugEvaluateOpenPalm(
            snapshot: makePalmSnapshot(minConfidence: 0.08, averageConfidence: 0.18)
        )

        poseVM.debugConfigurePalmPauseTestSession()
        poseVM.debugConsumePalmEvaluation(valid, timestamp: 0.0)
        poseVM.debugConsumePalmEvaluation(lowConfidence, timestamp: 0.3)

        if case let .cancelled(reason) = poseVM.palmGestureState {
            assert(reason.contains("steady") || reason.contains("view"), "Low confidence should cancel with a helpful reason.")
        } else {
            assertionFailure("Palm gesture should cancel when confidence drops.")
        }
        assert(!poseVM.isPauseGestureHoldActive, "Overlay should hide when gesture is cancelled.")
    }

    private static func testPalmGestureCancelsWhenMotionIsUnstable() {
        let poseVM = PoseViewModel()
        let first = PoseViewModel.debugEvaluateOpenPalm(snapshot: makePalmSnapshot(xOffset: 0.0))
        let moved = PoseViewModel.debugEvaluateOpenPalm(snapshot: makePalmSnapshot(xOffset: 0.09))

        poseVM.debugConfigurePalmPauseTestSession()
        poseVM.debugConsumePalmEvaluation(first, timestamp: 0.0)
        poseVM.debugConsumePalmEvaluation(moved, timestamp: 0.2)

        if case let .cancelled(reason) = poseVM.palmGestureState {
            assert(reason.contains("still"), "Unstable motion should cancel with a stillness hint.")
        } else {
            assertionFailure("Palm gesture should cancel when the hand moves too much.")
        }
    }

    private static func testManualPauseStillWorks() {
        let poseVM = PoseViewModel()
        poseVM.debugConfigurePalmPauseTestSession()

        poseVM.triggerManualPauseFlow()

        assert(!poseVM.isSessionActive, "Manual pause should still pause the session.")
        assert(poseVM.pauseActionSheetRequest?.source == .manual, "Manual pause should open the pause sheet with the manual source.")
        assert(poseVM.debugInteractionEventTypes.contains(.manualPauseTapped), "Manual pause should log manual_pause_tapped.")
        assert(poseVM.debugInteractionEventTypes.contains(.sessionPaused), "Manual pause should log session_paused.")
    }

    private static func testPalmOverlayVisibilityFollowsState() {
        let poseVM = PoseViewModel()
        let evaluation = PoseViewModel.debugEvaluateOpenPalm(snapshot: makePalmSnapshot())

        poseVM.debugConfigurePalmPauseTestSession()
        poseVM.debugConsumePalmEvaluation(evaluation, timestamp: 0.0)
        poseVM.debugConsumePalmEvaluation(evaluation, timestamp: 0.4)

        assert(poseVM.isPauseGestureHoldActive, "Hold overlay should be visible while the palm hold is in progress.")
        assert(!poseVM.showPauseGestureConfirmation, "Confirmation should not show before the hold completes.")

        poseVM.debugConsumePalmEvaluation(evaluation, timestamp: 1.21)
        assert(!poseVM.isPauseGestureHoldActive, "Hold overlay should hide after completion.")
        assert(poseVM.showPauseGestureConfirmation, "Confirmation should appear after a successful hold.")
        assert(poseVM.pauseGestureProgress >= 1.0, "Progress should complete when the gesture succeeds.")
    }

    private static func testDeepSquatRepCompletesAfterReturnToStand() {
        let analyzer = RepAnalyzer(config: Exercise.deepSquat.profile.engine)
        var reps = 0
        analyzer.onRepCompleted = { _ in reps += 1 }

        feedSamples(
            [12, 24, 46, 82, 104, 112, 106, 78, 45, 18],
            to: analyzer,
            step: 0.35
        )

        assert(reps == 1, "Deep squat should count one rep only after the user returns to the standing start.")
    }

    private static func testNoFalsePositiveRepDuringIdleDeepSquat() {
        let analyzer = RepAnalyzer(config: Exercise.deepSquat.profile.engine)
        var reps = 0
        analyzer.onRepCompleted = { _ in reps += 1 }

        feedSamples(
            [10, 12, 14, 13, 12, 11, 13, 12],
            to: analyzer,
            step: 0.30
        )

        assert(reps == 0, "Idle deep squat posture should not create false positive reps.")
    }

    private static func testDeepSquatStateAndWarningDetection() {
        let snapshot = PoseViewModel.debugAnalyzeMovement(
            exercise: .deepSquat,
            points: makeDeepSquatPoints(leanForward: true),
            previousMetric: 24
        )

        assert(snapshot?.phase == .raising || snapshot?.phase == .holding, "Deep squat analysis should enter the active squat phase when the user descends.")
        assert(snapshot?.warnings.contains(.trunkCompensation) == true, "Deep squat should flag trunk compensation when chest angle exceeds tolerance.")
        assert(snapshot?.hint.contains("chest up") == true, "Deep squat hint should coach the user to keep the chest up.")
    }

    private static func testDeepSquatDepthUsesStandingBaseline() {
        let snapshot = PoseViewModel.debugAnalyzeMovement(
            exercise: .deepSquat,
            points: makeShallowDeepSquatPoints(),
            previousMetric: 18
        )

        let progress = snapshot?.progress ?? 1
        let hint = snapshot?.hint ?? "nil"

        assert(
            progress < 0.85,
            "Deep squat progress should stay well below a completed squat when the hips do not lower away from the standing baseline. progress=\(progress), hint=\(hint)"
        )
        assert(
            hint.contains("Lower a bit more"),
            "Deep squat feedback should ask for more depth when knee bend is present but hip drop is shallow. progress=\(progress), hint=\(hint)"
        )
    }

    private static func testDeepSquatPresenceGateAllowsLowerBodyTracking() {
        var points = makeDeepSquatPoints(leanForward: false)
        points.removeValue(forKey: .rightShoulder)

        let isPresent = PoseViewModel.debugEvaluateBodyPresence(
            exercise: .deepSquat,
            points: points
        )

        assert(!isPresent, "Deep squat tracking should require both shoulders because torso lean is part of the configured safety checks.")
    }

    private static func testASLRRepCompletesAfterControlledLower() {
        let analyzer = RepAnalyzer(config: Exercise.activeStraightLegRaise.profile.engine)
        var reps = 0
        analyzer.onRepCompleted = { _ in reps += 1 }

        feedSamples(
            [9, 18, 36, 56, 64, 66, 65, 48, 22, 10],
            to: analyzer,
            step: 0.40
        )

        assert(reps == 1, "ASLR should only count once the raised leg returns to the start position.")
    }

    private static func testASLRSideDetectionAndKneeWarning() {
        let snapshot = PoseViewModel.debugAnalyzeMovement(
            exercise: .activeStraightLegRaise,
            points: makeASLRPoints(activeSide: .left, bentWorkingKnee: true),
            previousMetric: 12
        )

        assert(snapshot?.activeSide == .left, "ASLR should detect the raised leg as the active side.")
        assert(snapshot?.warnings.contains(.kneeBent) == true, "ASLR should warn when the working knee bends during the raise.")
        assert(snapshot?.hint.contains("knee straight") == true, "ASLR feedback should coach the user to keep the working knee straight.")
    }

    private static func testASLRAnalysisUsesNeckFallbackWhenShoulderMissing() {
        var points = makeASLRPoints(activeSide: .right, bentWorkingKnee: false)
        points.removeValue(forKey: .leftShoulder)
        points.removeValue(forKey: .rightShoulder)

        let snapshot = PoseViewModel.debugAnalyzeMovement(
            exercise: .activeStraightLegRaise,
            points: points,
            previousMetric: 12
        )

        assert(snapshot != nil, "ASLR analysis should still run when shoulders are weak but neck, hips, and legs are visible.")
        assert(snapshot?.activeSide == .right, "ASLR should keep side detection stable when shoulders fall back to neck alignment.")
    }

    private static func testASLRWeakTrackingReturnsNoAnalysis() {
        var points = makeASLRPoints(activeSide: .right, bentWorkingKnee: false)
        points.removeValue(forKey: .rightAnkle)

        let snapshot = PoseViewModel.debugAnalyzeMovement(
            exercise: .activeStraightLegRaise,
            points: points,
            previousMetric: 12
        )

        assert(snapshot == nil, "ASLR analysis should fail gracefully when required joints are missing.")
    }

    private static func makePalmSnapshot(
        minConfidence: Float = 0.95,
        averageConfidence: Float = 0.95,
        xOffset: CGFloat = 0.0
    ) -> PalmPoseSnapshot {
        PalmPoseSnapshot(
            wrist: CGPoint(x: 0.50 + xOffset, y: 0.18),
            thumbTip: CGPoint(x: 0.31 + xOffset, y: 0.49),
            thumbIP: CGPoint(x: 0.35 + xOffset, y: 0.42),
            indexMCP: CGPoint(x: 0.43 + xOffset, y: 0.32),
            indexPIP: CGPoint(x: 0.40 + xOffset, y: 0.45),
            indexTip: CGPoint(x: 0.37 + xOffset, y: 0.63),
            middleMCP: CGPoint(x: 0.50 + xOffset, y: 0.31),
            middlePIP: CGPoint(x: 0.50 + xOffset, y: 0.47),
            middleTip: CGPoint(x: 0.50 + xOffset, y: 0.68),
            ringMCP: CGPoint(x: 0.57 + xOffset, y: 0.32),
            ringPIP: CGPoint(x: 0.60 + xOffset, y: 0.45),
            ringTip: CGPoint(x: 0.63 + xOffset, y: 0.63),
            littleMCP: CGPoint(x: 0.64 + xOffset, y: 0.34),
            littlePIP: CGPoint(x: 0.68 + xOffset, y: 0.42),
            littleTip: CGPoint(x: 0.72 + xOffset, y: 0.58),
            minConfidence: minConfidence,
            averageConfidence: max(minConfidence, averageConfidence)
        )
    }

    private static func makeDeepSquatPoints(leanForward: Bool) -> [VNHumanBodyPoseObservation.JointName: CGPoint] {
        let shoulderY: CGFloat = leanForward ? 0.46 : 0.37
        let shoulderXOffset: CGFloat = leanForward ? 0.18 : 0.03
        let leftHip = CGPoint(x: 0.45, y: leanForward ? 0.62 : 0.58)
        let rightHip = CGPoint(x: 0.55, y: leanForward ? 0.62 : 0.58)
        let leftKnee = CGPoint(x: 0.46, y: leanForward ? 0.73 : 0.70)
        let rightKnee = CGPoint(x: 0.54, y: leanForward ? 0.73 : 0.70)
        let leftAnkle = CGPoint(x: 0.34, y: leanForward ? 0.84 : 0.87)
        let rightAnkle = CGPoint(x: 0.66, y: leanForward ? 0.84 : 0.87)

        return [
            .neck: CGPoint(x: 0.50 + shoulderXOffset, y: shoulderY - 0.05),
            .root: CGPoint(x: 0.50, y: leanForward ? 0.63 : 0.60),
            .leftShoulder: CGPoint(x: 0.40 + shoulderXOffset, y: shoulderY),
            .rightShoulder: CGPoint(x: 0.60 + shoulderXOffset, y: shoulderY),
            .leftHip: leftHip,
            .rightHip: rightHip,
            .leftKnee: leftKnee,
            .rightKnee: rightKnee,
            .leftAnkle: leftAnkle,
            .rightAnkle: rightAnkle
        ]
    }

    private static func makeShallowDeepSquatPoints() -> [VNHumanBodyPoseObservation.JointName: CGPoint] {
        [
            .neck: CGPoint(x: 0.50, y: 0.31),
            .root: CGPoint(x: 0.50, y: 0.60),
            .leftShoulder: CGPoint(x: 0.39, y: 0.36),
            .rightShoulder: CGPoint(x: 0.61, y: 0.36),
            .leftHip: CGPoint(x: 0.45, y: 0.58),
            .rightHip: CGPoint(x: 0.55, y: 0.58),
            .leftKnee: CGPoint(x: 0.38, y: 0.64),
            .rightKnee: CGPoint(x: 0.62, y: 0.64),
            .leftAnkle: CGPoint(x: 0.48, y: 0.87),
            .rightAnkle: CGPoint(x: 0.52, y: 0.87)
        ]
    }

    private static func makeASLRPoints(
        activeSide: ExerciseSide,
        bentWorkingKnee: Bool
    ) -> [VNHumanBodyPoseObservation.JointName: CGPoint] {
        let leftWorking = activeSide == .left
        let leftKnee = bentWorkingKnee && leftWorking
            ? CGPoint(x: 0.44, y: 0.40)
            : CGPoint(x: 0.36, y: 0.42)
        let rightKnee = bentWorkingKnee && !leftWorking
            ? CGPoint(x: 0.56, y: 0.40)
            : CGPoint(x: 0.64, y: 0.42)
        let leftAnkle = leftWorking
            ? CGPoint(x: 0.36, y: 0.24)
            : CGPoint(x: 0.28, y: 0.82)
        let rightAnkle = leftWorking
            ? CGPoint(x: 0.72, y: 0.82)
            : CGPoint(x: 0.64, y: 0.24)

        return [
            .neck: CGPoint(x: 0.32, y: 0.52),
            .root: CGPoint(x: 0.50, y: 0.58),
            .leftShoulder: CGPoint(x: 0.24, y: 0.50),
            .rightShoulder: CGPoint(x: 0.40, y: 0.50),
            .leftHip: CGPoint(x: 0.42, y: 0.58),
            .rightHip: CGPoint(x: 0.58, y: 0.58),
            .leftKnee: leftKnee,
            .rightKnee: rightKnee,
            .leftAnkle: leftAnkle,
            .rightAnkle: rightAnkle
        ]
    }
}
#endif
