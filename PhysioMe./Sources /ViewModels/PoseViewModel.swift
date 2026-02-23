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

    var eventId: String {
        switch self {
        case .shoulderRaise: return "ex_shoulder_raise"
        case .sitToStand: return "ex_sit_to_stand"
        case .heelRaise: return "ex_heel_raise"
        }
    }
}

// MARK: - Parameterized engine

enum WarningType: String, CaseIterable, Codable {
    case lowRange = "low_range"
    case highRange = "high_range"
    case tooFast = "too_fast"
    case tooSlow = "too_slow"
    case unstableHold = "unstable_hold"
    case outOfFrame = "out_of_frame"
}

enum PauseReason: String, Codable {
    case manual = "manual"
    case setRest = "set_rest"
    case outOfFrameAuto = "out_of_frame_auto"
    case other = "other"
}

enum SessionCompletionStatus: String, Codable {
    case inProgress = "in_progress"
    case completed = "completed"
    case abandoned = "abandoned"
}

enum PainLevel: String, CaseIterable, Codable {
    case none = "none"
    case mild = "mild"
    case moderate = "moderate"
    case severe = "severe"
}

struct PainCheckPrompt: Identifiable, Equatable {
    let id = UUID()
    let reason: String
    let triggeredAt: Date
}

struct AngleTargets {
    let upThreshold: CGFloat
    let downThreshold: CGFloat
    let targetBand: ClosedRange<CGFloat>
    let holdBand: ClosedRange<CGFloat>
}

struct RepRules {
    let requiredHoldSeconds: CFTimeInterval
    let minimumTravelDegrees: CGFloat
    let startTolerance: CGFloat
}

struct TempoThresholds {
    let minDuration: CFTimeInterval
    let maxDuration: CFTimeInterval
}

struct WarningRules {
    let lowRangeMargin: CGFloat
    let highRangeMargin: CGFloat
    let holdDriftTolerance: CGFloat
    let minTrackingConfidence: Float
    let minOverlayConfidence: Float
}

struct RiskRules {
    let lowScoreTrigger: Int
    let lowScoreStreakTrigger: Int
    let warningBurstTrigger: Int
    let painPromptCooldown: CFTimeInterval
}

struct ExerciseEngineConfig {
    let requiredJoints: [VNHumanBodyPoseObservation.JointName]
    let angleJoints: (
        VNHumanBodyPoseObservation.JointName,
        VNHumanBodyPoseObservation.JointName,
        VNHumanBodyPoseObservation.JointName
    )
    let angleTargets: AngleTargets
    let repRules: RepRules
    let tempo: TempoThresholds
    let warningRules: WarningRules
    let riskRules: RiskRules
}

struct ExerciseProfile {
    let name: String
    let lowHint: String
    let highHint: String
    let engine: ExerciseEngineConfig
}

extension Exercise {
    var profile: ExerciseProfile {
        switch self {
        case .shoulderRaise:
            return ExerciseProfile(
                name: "Shoulder Raise",
                lowHint: "Gently lift your right arm towards shoulder height.",
                highHint: "Great, hold your arm steady for a moment.",
                engine: ExerciseEngineConfig(
                    requiredJoints: [.neck, .root, .rightHip, .rightShoulder, .rightElbow],
                    angleJoints: (.rightHip, .rightShoulder, .rightElbow),
                    angleTargets: AngleTargets(
                        upThreshold: 110,
                        downThreshold: 60,
                        targetBand: 122...142,
                        holdBand: 108...145
                    ),
                    repRules: RepRules(
                        requiredHoldSeconds: 0.7,
                        minimumTravelDegrees: 32,
                        startTolerance: 8
                    ),
                    tempo: TempoThresholds(
                        minDuration: 0.6,
                        maxDuration: 2.4
                    ),
                    warningRules: WarningRules(
                        lowRangeMargin: 8,
                        highRangeMargin: 10,
                        holdDriftTolerance: 12,
                        minTrackingConfidence: 0.36,
                        minOverlayConfidence: 0.18
                    ),
                    riskRules: RiskRules(
                        lowScoreTrigger: 55,
                        lowScoreStreakTrigger: 2,
                        warningBurstTrigger: 3,
                        painPromptCooldown: 90
                    )
                )
            )

        case .sitToStand:
            return ExerciseProfile(
                name: "Sit-to-Stand",
                lowHint: "Lean slightly forward and prepare to stand.",
                highHint: "Nice stand. Stay tall, then sit back with control.",
                engine: ExerciseEngineConfig(
                    requiredJoints: [.neck, .root, .rightHip, .rightKnee, .rightAnkle],
                    angleJoints: (.rightHip, .rightKnee, .rightAnkle),
                    angleTargets: AngleTargets(
                        upThreshold: 150,
                        downThreshold: 100,
                        targetBand: 154...172,
                        holdBand: 148...176
                    ),
                    repRules: RepRules(
                        requiredHoldSeconds: 0.5,
                        minimumTravelDegrees: 26,
                        startTolerance: 8
                    ),
                    tempo: TempoThresholds(
                        minDuration: 1.0,
                        maxDuration: 3.8
                    ),
                    warningRules: WarningRules(
                        lowRangeMargin: 7,
                        highRangeMargin: 12,
                        holdDriftTolerance: 14,
                        minTrackingConfidence: 0.36,
                        minOverlayConfidence: 0.18
                    ),
                    riskRules: RiskRules(
                        lowScoreTrigger: 55,
                        lowScoreStreakTrigger: 2,
                        warningBurstTrigger: 3,
                        painPromptCooldown: 90
                    )
                )
            )

        case .heelRaise:
            return ExerciseProfile(
                name: "Heel Raise",
                lowHint: "Rise up through your toes in a smooth lift.",
                highHint: "Good height. Hold the lift for a moment.",
                engine: ExerciseEngineConfig(
                    requiredJoints: [.neck, .root, .rightHip, .rightKnee, .rightAnkle],
                    angleJoints: (.rightHip, .rightKnee, .rightAnkle),
                    angleTargets: AngleTargets(
                        upThreshold: 140,
                        downThreshold: 100,
                        targetBand: 145...162,
                        holdBand: 138...166
                    ),
                    repRules: RepRules(
                        requiredHoldSeconds: 0.5,
                        minimumTravelDegrees: 24,
                        startTolerance: 8
                    ),
                    tempo: TempoThresholds(
                        minDuration: 0.7,
                        maxDuration: 2.8
                    ),
                    warningRules: WarningRules(
                        lowRangeMargin: 7,
                        highRangeMargin: 10,
                        holdDriftTolerance: 12,
                        minTrackingConfidence: 0.36,
                        minOverlayConfidence: 0.18
                    ),
                    riskRules: RiskRules(
                        lowScoreTrigger: 55,
                        lowScoreStreakTrigger: 2,
                        warningBurstTrigger: 3,
                        painPromptCooldown: 90
                    )
                )
            )
        }
    }
}

// MARK: - Rep analysis

struct RepMetrics {
    let duration: CFTimeInterval
    let peakAngle: CGFloat
    let holdDuration: CFTimeInterval
    let score: Int
    let label: String
    let warnings: [WarningType]
}

final class RepAnalyzer {
    private var config: ExerciseEngineConfig

    var onRepCompleted: ((RepMetrics) -> Void)?

    private var inRep = false
    private var startTime: CFTimeInterval = 0
    private var peakAngle: CGFloat = 0
    private var holdStart: CFTimeInterval?
    private var holdMinAngle: CGFloat = .greatestFiniteMagnitude
    private var holdMaxAngle: CGFloat = 0

    init(config: ExerciseEngineConfig) {
        self.config = config
    }

    func updateConfig(_ newConfig: ExerciseEngineConfig) {
        config = newConfig
        reset()
    }

    func reset() {
        inRep = false
        startTime = 0
        peakAngle = 0
        holdStart = nil
        holdMinAngle = .greatestFiniteMagnitude
        holdMaxAngle = 0
    }

    func addSample(angle: CGFloat, time: CFTimeInterval) {
        let targets = config.angleTargets
        let repRules = config.repRules

        if !inRep {
            if angle <= targets.downThreshold + repRules.startTolerance {
                inRep = true
                startTime = time
                peakAngle = angle
                holdStart = nil
                holdMinAngle = .greatestFiniteMagnitude
                holdMaxAngle = 0
            }
            return
        }

        peakAngle = max(peakAngle, angle)

        if angle >= targets.upThreshold {
            if holdStart == nil {
                holdStart = time
                holdMinAngle = angle
                holdMaxAngle = angle
            } else {
                holdMinAngle = min(holdMinAngle, angle)
                holdMaxAngle = max(holdMaxAngle, angle)
            }
        } else if holdStart != nil && angle < targets.holdBand.lowerBound {
            holdStart = nil
            holdMinAngle = .greatestFiniteMagnitude
            holdMaxAngle = 0
        }

        let duration = time - startTime
        let holdDuration = holdStart.map { time - $0 } ?? 0
        let enoughTravel = (peakAngle - targets.downThreshold) >= repRules.minimumTravelDegrees
        let holdSatisfied = repRules.requiredHoldSeconds <= 0 || holdDuration >= repRules.requiredHoldSeconds

        if angle >= targets.upThreshold && enoughTravel && holdSatisfied {
            let drift = holdMaxAngle > 0 && holdMinAngle < .greatestFiniteMagnitude
                ? (holdMaxAngle - holdMinAngle)
                : 0
            let metrics = scoreRep(
                peakAngle: peakAngle,
                duration: duration,
                holdDuration: holdDuration,
                holdDrift: drift
            )
            reset()
            onRepCompleted?(metrics)
            return
        }

        if duration > max(config.tempo.maxDuration * 2.5, 4.0) {
            reset()
        }
    }

    private func scoreRep(
        peakAngle: CGFloat,
        duration: CFTimeInterval,
        holdDuration: CFTimeInterval,
        holdDrift: CGFloat
    ) -> RepMetrics {
        var score = 100
        var messages: [String] = []
        var warnings: Set<WarningType> = []

        let targets = config.angleTargets
        let warningRules = config.warningRules

        if peakAngle < targets.targetBand.lowerBound - warningRules.lowRangeMargin {
            score -= 35
            warnings.insert(.lowRange)
            messages.append("Try lifting a little higher.")
        } else if peakAngle > targets.targetBand.upperBound + warningRules.highRangeMargin {
            score -= 10
            warnings.insert(.highRange)
            messages.append("Good effort - keep the top range controlled.")
        } else {
            messages.append("Great range of motion.")
        }

        if duration < config.tempo.minDuration {
            score -= 20
            warnings.insert(.tooFast)
            messages.append("Slow the movement slightly.")
        } else if duration > config.tempo.maxDuration {
            score -= 15
            warnings.insert(.tooSlow)
            messages.append("You can move a little more smoothly.")
        }

        if config.repRules.requiredHoldSeconds > 0 {
            if holdDuration < config.repRules.requiredHoldSeconds {
                score -= 15
                warnings.insert(.unstableHold)
                messages.append("Hold the top position a bit longer.")
            } else if holdDrift > warningRules.holdDriftTolerance {
                score -= 10
                warnings.insert(.unstableHold)
                messages.append("Keep the hold steadier.")
            }
        }

        if messages.isEmpty {
            messages.append("Good rep.")
        }

        score = max(0, min(100, score))

        return RepMetrics(
            duration: duration,
            peakAngle: peakAngle,
            holdDuration: holdDuration,
            score: score,
            label: messages.joined(separator: " "),
            warnings: Array(warnings)
        )
    }
}

// MARK: - Movement phase for sequence steps

enum MovementPhase: String {
    case start
    case raising
    case holding
    case lowering
}

private enum WarningSource {
    case tracking
    case movement
}

private enum MovementWarningSeverity: String {
    case low
    case medium
    case high

    var riskPoints: Int {
        switch self {
        case .low: return 1
        case .medium: return 2
        case .high: return 4
        }
    }
}

#if DEBUG
enum MovementSeverity: String, CaseIterable {
    case low
    case medium
    case high
}
#endif

private struct TrackingWarningEvent {
    let timestamp: CFTimeInterval
    let type: WarningType
}

private struct MovementWarningEvent {
    let timestamp: CFTimeInterval
    let type: WarningType
    let severity: MovementWarningSeverity
}

enum TrackingIssueType: String, Codable, CaseIterable {
    case ok
    case lowLight
    case outOfFrame
    case occlusion
    case initializing
}

struct TrackingDiagnostics {
    let issueType: TrackingIssueType
    let messageTitle: String
    let messageBody: String
    let recommendedAction: String?
    let confidenceMin: Float
    let missingJointCount: Int
    let lastUpdatedAt: Date
}

private struct RequiredJointConfidenceSample {
    let timestamp: CFTimeInterval
    let minConfidence: Float
    let avgConfidence: Float
    let missingJointRatio: Float
    let missingJointCount: Int
}

struct RepResumeGate {
    private(set) var ignoreUntil: CFTimeInterval = 0

    mutating func arm(after timestamp: CFTimeInterval, grace: CFTimeInterval = 0.40) {
        ignoreUntil = max(ignoreUntil, timestamp + grace)
    }

    mutating func reset() {
        ignoreUntil = 0
    }

    func allows(sampleAt timestamp: CFTimeInterval) -> Bool {
        timestamp >= ignoreUntil
    }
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
    @Published var isBodyInFrame = false

    @Published var warningCountsByType: [String: Int] = [:]
    @Published var pauseTimestamps: [Date] = []
    @Published var trackingLossTimestamps: [Date] = []
    @Published var completionStatus: SessionCompletionStatus = .inProgress

    @Published var recenterOverlayVisible = false
    @Published var trackingLossDuration: Double = 0
    @Published var trackingIssueType: TrackingIssueType = .initializing
    @Published var trackingGuidanceTitle: String = "Getting ready..."
    @Published var trackingGuidanceBody: String = "Stand still for a moment."
    @Published var trackingGuidanceActionLabel: String?
    @Published var trackingLastGoodTime: Date?
    @Published var trackingDiagnostics: TrackingDiagnostics = TrackingDiagnostics(
        issueType: .initializing,
        messageTitle: "Getting ready...",
        messageBody: "Stand still for a moment.",
        recommendedAction: nil,
        confidenceMin: 0,
        missingJointCount: 0,
        lastUpdatedAt: Date()
    )
    @Published var trackingGatePassed = false
    @Published var trackingAvgConfidenceAcrossRequiredJoints: Float = 0
    @Published var trackingMinConfidenceAcrossRequiredJoints: Float = 0
    @Published var trackingMissingJointRatio: Float = 1
    @Published var trackingMissingJointCount = 0

    @Published var pendingPainCheck: PainCheckPrompt?
    @Published var lastSessionReview: SessionReviewRecord?
    @Published var safetyPauseState: SafetyPauseState?
    @Published var mlCurrentPrediction: StrugglePrediction = .unavailable
    @Published var isMLModelAvailable = false
#if DEBUG
    @Published var mlDebugText: String = "ML: --"
    @Published var mlDebugSustainText: String = ""
    @Published var isMLDebugOverlayEnabled = false
    @Published var mlDebugForceStruggleLive = false
    @Published var mlDebugForceUnsafeLive = false
    @Published var mlDebugLastInferenceAgeSeconds: TimeInterval?
    @Published var mlDebugInferenceTickCount: Int = 0
    @Published var mlDebugInferenceStatusText: String = ""
    @Published var mlDebugRiskLine: String = ""
    @Published var mlDebugGateLine: String = ""
    @Published var mlDebugTrackingLine: String = ""
#endif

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

    private var patientId: String? {
        UserDefaults.standard.string(forKey: "patient_id")
    }

    private var planVersion: String? {
        UserDefaults.standard.string(forKey: "plan_version")
    }

    // Speech throttling
    private var lastSpokenTime: CFTimeInterval = 0
    private let speechCooldown: CFTimeInterval = 1.5

    // Movement tracking
    private var lastAngle: CGFloat = 0
    private var repResumeGate = RepResumeGate()
    private var pausedMovementPhase: MovementPhase = .start

    // Presence gating
    private let minTrackingJoints = 6
    private let minTorsoJoints = 3
    private let minBodyWidth: CGFloat = 0.14
    private let minBodyHeight: CGFloat = 0.22
    private let minBodyArea: CGFloat = 0.045
    private let minCenterInset: CGFloat = 0.04
    private let framesToConfirmPresence = 3
    private let framesToLosePresence = 9
    private var consecutivePresentFrames = 0
    private var consecutiveMissingFrames = 0
    private var bodyInFrameInternal = false

    // Out-of-frame timers
    private let trackingLossIgnoreSeconds: CFTimeInterval = 1.0
    private let trackingLossPauseSeconds: CFTimeInterval = 3.0
    private var trackingLossStartTime: CFTimeInterval?
    private var didWarnTrackingLoss = false
    private var didAutoPauseTrackingLoss = false

    // Session log state
    private var hasActiveSessionLog = false
    private var sessionId: String = UUID().uuidString
    private var sessionStartedAt: Date = Date()
    private var warningCountsInternal: [WarningType: Int] = [:]
    private var trackingWarningCountsInternal: [WarningType: Int] = [:]
    private var movementWarningCountsInternal: [WarningType: Int] = [:]
    private var recentTrackingWarningEvents: [TrackingWarningEvent] = []
    private var recentMovementWarningEvents: [MovementWarningEvent] = []
    private var pauseTimesInternal: [Date] = []
    private var trackingLossTimesInternal: [Date] = []
    private var painEventsInternal: [TherapistPainEvent] = []
    private var completionStatusInternal: SessionCompletionStatus = .inProgress

    // Risk / pain checks
    private var movementRiskScore = 0
    private var consecutiveRiskThresholdWindows = 0
    private var lastMovementRiskDecayTime: CFTimeInterval = 0
    private var requiredJointConfidenceGateStart: CFTimeInterval?
    private var movementWarningConfidenceGateOpen = false
    private var requiredJointsMinConfidenceLive: Float = 0
    private var requiredJointsStableSecondsLive: CFTimeInterval = 0
    private var requiredJointsRollingMinConfidence: Float = 0
    private var requiredJointsRollingAvgConfidence: Float = 0
    private var requiredJointsRollingMissingRatio: Float = 1
    private var requiredJointsRollingMissingCount: Int = 0
    private var trackingConfidenceSamples: [RequiredJointConfidenceSample] = []
    private var trackingGatePassedInternal = false
    private var trackingIssueTypeInternal: TrackingIssueType = .initializing
    private var trackingLastGoodWindowAt: CFTimeInterval?
    private var trackingLastGoodDateInternal: Date?
    private var lastTrackingGuidanceUpdateAt: CFTimeInterval = 0
    private let trackingGuidanceUpdateIntervalSeconds: CFTimeInterval = 1.0
    private let trackingStatsWindowSeconds: CFTimeInterval = 1.0
    private let trackingInitializationGraceSeconds: CFTimeInterval = 2.0
    private let trackingJointPresentThreshold: Float = 0.2
    private var lastTrackingPausedAt: Date?
    private let defaultPainCheckCooldownSeconds: CFTimeInterval = 90
    private let defaultMovementWarningConfidenceThreshold: Float = 0.6
    private let defaultMovementWarningConfidenceSustainSeconds: CFTimeInterval = 0.8
    private let warningRollingWindowSeconds: CFTimeInterval = 10
    private let movementRiskDecayStepSeconds: CFTimeInterval = 10
    private let movementRiskScoreThreshold = 6
    private var lastPainPromptTime: CFTimeInterval = -10_000

    // ML temporal safety
    private let poseWindowBuffer = PoseWindowBuffer(windowSizeFrames: 60, targetFPS: 15, minFramesForInference: 30)
    private let struggleClassifier = StruggleClassifierEngine()
    private var hysteresisPolicy = StruggleHysteresisPolicy()
    private let inferenceIntervalSeconds: CFTimeInterval = 0.5
    private var lastInferenceTime: CFTimeInterval = 0
    private var safetyRestTimer: Timer?
    private var latestSafetyPainReport: SafetyPainReport?
    private var currentPauseTrigger: PauseTriggerContext?
#if DEBUG
    private var lastMLLogTime: CFTimeInterval = 0
#endif

    // MARK: - Coaching phrase banks

    private let excellentPhrases = [
        "That looked strong. Keep going like this.",
        "Nice control and range. You're doing really well.",
        "Great rep. Your form is looking solid."
    ]

    private let goodPhrases = [
        "Good work. Stay steady and keep your breathing relaxed.",
        "Nice rep. Focus on repeating the same smooth movement.",
        "You're on track. Keep your shoulders relaxed and controlled."
    ]

    private let okayPhrases = [
        "Nice effort. Next rep, focus on moving a little more smoothly.",
        "You're doing fine. Try to keep the motion steady and controlled.",
        "Good attempt. Let's make the next rep a touch more even."
    ]

    private let correctionPhrases = [
        "It's okay. Slow it down and lift a little higher on the next rep.",
        "Don't rush. Focus on control first, height second.",
        "Take your time. Small adjustments each rep will add up."
    ]

    private func ensureMain(_ work: @escaping () -> Void) {
        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }

    private var effectiveMovementWarningConfidenceThreshold: Float {
#if DEBUG
        if let value = UserDefaults.standard.object(forKey: "debugMovementGateMinConfidence") as? NSNumber {
            return Float(min(0.8, max(0.2, value.doubleValue)))
        }
#endif
        return defaultMovementWarningConfidenceThreshold
    }

    private var effectiveMovementWarningStableSeconds: CFTimeInterval {
#if DEBUG
        if let value = UserDefaults.standard.object(forKey: "debugMovementGateStableSeconds") as? NSNumber {
            return min(1.5, max(0.0, value.doubleValue))
        }
#endif
        return defaultMovementWarningConfidenceSustainSeconds
    }

    private var effectivePainCheckCooldownSeconds: CFTimeInterval {
#if DEBUG
        if let value = UserDefaults.standard.object(forKey: "debugPainCheckCooldownSeconds") as? NSNumber {
            return max(0, min(300, value.doubleValue))
        }
#endif
        return defaultPainCheckCooldownSeconds
    }

#if DEBUG
    private enum DebugDefaultsKey {
        static let showMLOverlay = "debugShowMLOverlay"
        static let forceStruggle = "forceStruggle"
        static let forceUnsafe = "forceUnsafe"
        static let movementGateMinConfidence = "debugMovementGateMinConfidence"
        static let movementGateStableSeconds = "debugMovementGateStableSeconds"
        static let painCheckCooldownSeconds = "debugPainCheckCooldownSeconds"
    }
#endif

    // MARK: - Init

    init() {
        repAnalyzer = RepAnalyzer(config: Exercise.shoulderRaise.profile.engine)
        setupRepAnalyzer()
        hint = Exercise.shoulderRaise.profile.lowHint
        isMLModelAvailable = struggleClassifier.isAvailable
#if DEBUG
        isMLDebugOverlayEnabled = UserDefaults.standard.bool(forKey: DebugDefaultsKey.showMLOverlay)
        if UserDefaults.standard.object(forKey: DebugDefaultsKey.movementGateMinConfidence) == nil {
            UserDefaults.standard.set(defaultMovementWarningConfidenceThreshold, forKey: DebugDefaultsKey.movementGateMinConfidence)
        }
        if UserDefaults.standard.object(forKey: DebugDefaultsKey.movementGateStableSeconds) == nil {
            UserDefaults.standard.set(defaultMovementWarningConfidenceSustainSeconds, forKey: DebugDefaultsKey.movementGateStableSeconds)
        }
        if UserDefaults.standard.object(forKey: DebugDefaultsKey.painCheckCooldownSeconds) == nil {
            UserDefaults.standard.set(defaultPainCheckCooldownSeconds, forKey: DebugDefaultsKey.painCheckCooldownSeconds)
        }
        mlDebugText = struggleClassifier.isAvailable ? "ML MODEL ready" : "ML unavailable (rule fallback)"
        mlDebugSustainText = "u:0.0s s:0.0s clear:0.0s"
        mlDebugInferenceStatusText = "Waiting for inference ticks"
        mlDebugRiskLine = "risk:0 track10s:0 move10s:0 cooldown:0s"
        mlDebugGateLine = "gate:false minConf:0.00 stable:0.0s lastMove:-"
        mlDebugTrackingLine = "track initializing avg:0.00 miss:1.00 goodAge:--"
        refreshMLDebugEngineSnapshot(now: CACurrentMediaTime())
        print(struggleClassifier.debugDescribeModel())
        PoseSafetySelfTests.runOnce()
#endif
    }

#if DEBUG
    private func refreshMLDebugEngineSnapshot(now: TimeInterval, statusText: String? = nil) {
        let snapshot = StruggleClassifierEngine.debugSnapshot(now: now)
        let riskLine = makeDebugRiskLine(now: now)
        let gateLine = makeDebugGateLine()
        let trackingLine = makeDebugTrackingLine(now: now)
        DispatchQueue.main.async {
            self.mlDebugForceUnsafeLive = snapshot.forceUnsafe
            self.mlDebugForceStruggleLive = snapshot.forceStruggle
            self.mlDebugInferenceTickCount = snapshot.inferenceTickCount
            self.mlDebugLastInferenceAgeSeconds = snapshot.lastInferenceAgeSeconds
            self.mlDebugRiskLine = riskLine
            self.mlDebugGateLine = gateLine
            self.mlDebugTrackingLine = trackingLine
            if let statusText {
                self.mlDebugInferenceStatusText = statusText
            }
        }
    }

    func debugInjectMovementWarning(severity: MovementSeverity) {
        let now = CACurrentMediaTime()
        let warningType: WarningType
        let mappedSeverity: MovementWarningSeverity

        switch severity {
        case .low:
            warningType = .tooFast
            mappedSeverity = .low
        case .medium:
            warningType = .lowRange
            mappedSeverity = .medium
        case .high:
            warningType = .unstableHold
            mappedSeverity = .high
        }

        evaluateMovementRiskEvents(
            events: [(type: warningType, severity: mappedSeverity)],
            now: now,
            bypassConfidenceGate: true
        )
#if DEBUG
        refreshMLDebugEngineSnapshot(now: now, statusText: "Injected \(severity.rawValue.uppercased()) movement warning")
#endif
    }

    func toggleMLDebugOverlay() {
        setDebugShowMLOverlay(!isMLDebugOverlayEnabled)
    }

    var debugForceStruggle: Bool {
        UserDefaults.standard.bool(forKey: DebugDefaultsKey.forceStruggle)
    }

    var debugForceUnsafe: Bool {
        UserDefaults.standard.bool(forKey: DebugDefaultsKey.forceUnsafe)
    }

    func syncDebugFlagsFromDefaults() {
        isMLDebugOverlayEnabled = UserDefaults.standard.bool(forKey: DebugDefaultsKey.showMLOverlay)
    }

    func setDebugShowMLOverlay(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: DebugDefaultsKey.showMLOverlay)
        isMLDebugOverlayEnabled = enabled
    }

    func setDebugForceStruggle(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: DebugDefaultsKey.forceStruggle)
        if enabled {
            UserDefaults.standard.set(false, forKey: DebugDefaultsKey.forceUnsafe)
        }
    }

    func setDebugForceUnsafe(_ enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: DebugDefaultsKey.forceUnsafe)
        if enabled {
            UserDefaults.standard.set(false, forKey: DebugDefaultsKey.forceStruggle)
        }
    }

    func resetDebugFlags() {
        UserDefaults.standard.set(false, forKey: DebugDefaultsKey.showMLOverlay)
        UserDefaults.standard.set(false, forKey: DebugDefaultsKey.forceStruggle)
        UserDefaults.standard.set(false, forKey: DebugDefaultsKey.forceUnsafe)
        syncDebugFlagsFromDefaults()
        refreshMLDebugEngineSnapshot(now: CACurrentMediaTime())
    }

    func debugModelDescription() -> String {
        struggleClassifier.debugDescribeModel()
    }

    func debugRecordLatestWindow(label: PoseRecordingLabel) -> URL? {
        guard poseWindowBuffer.frameCount >= poseWindowBuffer.maxFrames,
              let window = poseWindowBuffer.makeWindow() else {
            return nil
        }

        do {
            return try PoseRecordingService.shared.saveLatestWindow(
                window,
                label: label,
                exerciseName: activeProfile.name,
                fps: poseWindowBuffer.targetFPS
            )
        } catch {
            print("[ML] Debug recording failed: \(error)")
            return nil
        }
    }

    func debugRecordingFiles() -> [URL] {
        PoseRecordingService.shared.allRecordingFiles()
    }
#endif

    private func setupRepAnalyzer() {
        repAnalyzer.onRepCompleted = { [weak self] rep in
            guard let self = self else { return }

            DispatchQueue.main.async {
                self.reps += 1
                self.lastRepScore = rep.score
                self.hint = rep.label
            }

            self.evaluateRiskPatterns(using: rep)
            self.provideVoiceFeedback(for: rep)
        }
    }

    // MARK: - Session controls

    func startSession() {
        guard Thread.isMainThread else {
            ensureMain { [weak self] in self?.startSession() }
            return
        }

        beginSessionLogIfNeeded()

        isSessionActive = true
        reps = 0
        lastRepScore = 0
        movementPhase = .start
        lastAngle = 0
        angleProgress = 0
        displayAngle = 0
        currentPoints = [:]
        pausedMovementPhase = .start
        currentPauseTrigger = nil
        lastTrackingPausedAt = nil
        trackingIssueType = .initializing
        trackingGuidanceTitle = "Getting ready..."
        trackingGuidanceBody = "Stand still for a moment."
        trackingGuidanceActionLabel = nil
        trackingLastGoodTime = nil
        trackingLastGoodDateInternal = nil
        trackingIssueTypeInternal = .initializing
        trackingGatePassedInternal = false
        trackingDiagnostics = TrackingDiagnostics(
            issueType: .initializing,
            messageTitle: "Getting ready...",
            messageBody: "Stand still for a moment.",
            recommendedAction: nil,
            confidenceMin: 0,
            missingJointCount: 0,
            lastUpdatedAt: Date()
        )

        resetPresenceAndTrackingLossState()
        resetMLRuntime(clearPauseOverlay: true)
        resetRiskEvaluationState()

        repAnalyzer.reset()
        repResumeGate.reset()
        sessionStart = Date()
        startTimer()

        let intro = "Let's begin your \(activeProfile.name). Move at a comfortable pace and focus on smooth, controlled movement."
        speak(intro)
    }

    func markSessionCompleted() {
        guard Thread.isMainThread else {
            ensureMain { [weak self] in self?.markSessionCompleted() }
            return
        }

        completionStatusInternal = .completed
        publishCompletionStatus()
    }

    func stopSession() {
        guard Thread.isMainThread else {
            ensureMain { [weak self] in self?.stopSession() }
            return
        }

        if isSessionActive {
            isSessionActive = false
            stopTimer()
        }

        resetPresenceAndTrackingLossState()
        resetMLRuntime(clearPauseOverlay: true)
        resetRiskEvaluationState()
        repAnalyzer.reset()
        repResumeGate.reset()
        currentPauseTrigger = nil

        guard hasActiveSessionLog else { return }

        if completionStatusInternal == .inProgress {
            completionStatusInternal = .abandoned
        }
        publishCompletionStatus()
        finalizeSessionLog()

        let outro: String
        if completionStatusInternal == .completed {
            outro = "Session complete. Great work today."
        } else {
            outro = "Session paused. Take a breath and continue when you're ready."
        }
        speak(outro)
    }

    func pauseTracking(reason: PauseReason = .manual, speakMessage: Bool = true) {
        guard Thread.isMainThread else {
            ensureMain { [weak self] in
                self?.pauseTracking(reason: reason, speakMessage: speakMessage)
            }
            return
        }

        guard isSessionActive else { return }

        pausedMovementPhase = movementPhase
        isSessionActive = false
        lastTrackingPausedAt = Date()
        stopTimer()
        repAnalyzer.reset()
        movementPhase = .start

        recordPauseTimestamp(Date())

        if speakMessage {
            let message: String
            switch reason {
            case .outOfFrameAuto:
                message = "Tracking paused because I could not see you in frame."
            default:
                message = "Paused. Take your time and resume when you are ready."
            }
            speak(message)
        }
    }

    func resumeTracking() {
        guard Thread.isMainThread else {
            ensureMain { [weak self] in self?.resumeTracking() }
            return
        }

        guard !isSessionActive else { return }

        isSessionActive = true
        startTimer()
        repAnalyzer.reset()
        repResumeGate.arm(after: CACurrentMediaTime())

        if isBodyInFrame {
            recenterOverlayVisible = false
            trackingLossDuration = 0
        }

        let message = "Resuming now. Focus on smooth and controlled movement."
        speak(message)
    }

    func resetSession() {
        guard Thread.isMainThread else {
            ensureMain { [weak self] in self?.resetSession() }
            return
        }

        reps = 0
        lastRepScore = 0
        movementPhase = .start
        lastAngle = 0
        angleProgress = 0
        displayAngle = 0
        currentPoints = [:]
        sessionStart = isSessionActive ? Date() : nil
        pausedMovementPhase = .start
        currentPauseTrigger = nil
        lastTrackingPausedAt = nil
        trackingIssueType = .initializing
        trackingGuidanceTitle = "Getting ready..."
        trackingGuidanceBody = "Stand still for a moment."
        trackingGuidanceActionLabel = nil
        trackingLastGoodTime = nil
        trackingLastGoodDateInternal = nil
        trackingIssueTypeInternal = .initializing
        trackingGatePassedInternal = false
        trackingDiagnostics = TrackingDiagnostics(
            issueType: .initializing,
            messageTitle: "Getting ready...",
            messageBody: "Stand still for a moment.",
            recommendedAction: nil,
            confidenceMin: 0,
            missingJointCount: 0,
            lastUpdatedAt: Date()
        )

        resetPresenceAndTrackingLossState()
        resetMLRuntime(clearPauseOverlay: true)
        resetRiskEvaluationState()

        repAnalyzer.reset()
        repResumeGate.reset()
    }

    func toggleVoice() {
        guard Thread.isMainThread else {
            ensureMain { [weak self] in self?.toggleVoice() }
            return
        }

        voiceOn.toggle()
    }

    func setExercise(_ ex: Exercise) {
        guard Thread.isMainThread else {
            ensureMain { [weak self] in self?.setExercise(ex) }
            return
        }

        if hasActiveSessionLog && completionStatusInternal == .inProgress {
            completionStatusInternal = .abandoned
            publishCompletionStatus()
            finalizeSessionLog()
        }

        exercise = ex
        repAnalyzer.updateConfig(ex.profile.engine)
        hint = ex.profile.lowHint
        resetSession()

        let message = "Switching to \(ex.profile.name). Take a moment to get into a comfortable starting position."
        speak(message)
    }

    func submitPainCheck(level: PainLevel) {
        guard Thread.isMainThread else {
            ensureMain { [weak self] in self?.submitPainCheck(level: level) }
            return
        }

        guard let prompt = pendingPainCheck else { return }

        let event = TherapistPainEvent(
            id: UUID().uuidString,
            sessionId: sessionId,
            exerciseName: activeProfile.name,
            timestamp: Date(),
            level: level.rawValue,
            reason: prompt.reason,
            warningSnapshot: warningCountsAsStringKeys()
        )

        painEventsInternal.append(event)

        if level == .moderate || level == .severe {
            TherapistEventService.shared.sendPainEvent(event)
        }

        if level == .severe && isSessionActive {
            pauseTracking(reason: .manual, speakMessage: false)
            DispatchQueue.main.async {
                self.hint = "Session paused due to pain check. Please rest and contact your therapist if pain continues."
            }
        }

        pendingPainCheck = nil

        let reply: String
        switch level {
        case .none:
            reply = "Great. Let's continue at a comfortable pace."
        case .mild:
            reply = "Thanks for letting me know. Keep movements gentle and controlled."
        case .moderate:
            reply = "Thanks. I've sent this pain event to your therapist review log."
        case .severe:
            reply = "I have paused the session and sent this pain event to your therapist review log."
        }
        speak(reply)
    }

    func clearPainCheckPrompt() {
        guard Thread.isMainThread else {
            ensureMain { [weak self] in self?.clearPainCheckPrompt() }
            return
        }

        pendingPainCheck = nil
    }

    func handleSafetyPrimaryAction() {
        guard Thread.isMainThread else {
            ensureMain { [weak self] in self?.handleSafetyPrimaryAction() }
            return
        }

        guard let state = safetyPauseState else { return }

        if !state.hasStartedRestCountdown {
            startSafetyRestCountdown(seconds: 20)
            return
        }

        guard state.restSecondsRemaining <= 0, state.canResume else { return }
        resumeFromSafetyPause()
    }

    func tryAgainAfterSafetyPause() {
        guard Thread.isMainThread else {
            ensureMain { [weak self] in self?.tryAgainAfterSafetyPause() }
            return
        }

        guard safetyPauseState != nil else { return }
        clearSafetyRestTimer()
        hysteresisPolicy.markResumed()
        safetyPauseState = nil
        latestSafetyPainReport = nil
        currentPauseTrigger = nil
        resetSession()
        startSession()
    }

    func endSafetyPause() {
        guard Thread.isMainThread else {
            ensureMain { [weak self] in self?.endSafetyPause() }
            return
        }

        clearSafetyRestTimer()
        safetyPauseState = nil
        latestSafetyPainReport = nil
        currentPauseTrigger = nil
        hysteresisPolicy.markResumed()
        stopSession()
    }

    func submitSafetyPainReport(_ report: SafetyPainReport) {
        guard Thread.isMainThread else {
            ensureMain { [weak self] in self?.submitSafetyPainReport(report) }
            return
        }

        latestSafetyPainReport = report

        let painEvent = TherapistPainEvent(
            id: UUID().uuidString,
            sessionId: sessionId,
            exerciseName: activeProfile.name,
            timestamp: Date(),
            level: report.rawValue.lowercased(),
            reason: "Safety pause pain report",
            warningSnapshot: warningCountsAsStringKeys()
        )
        painEventsInternal.append(painEvent)
        TherapistEventService.shared.sendPainEvent(painEvent)

        if report == .severe {
            DispatchQueue.main.async {
                self.hint = "Severe pain reported. Please stop and contact your therapist."
            }
        }
    }

    // MARK: - Timer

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
            guard let obs = request.results?.first as? VNHumanBodyPoseObservation else {
                handleNoObservation()
                return
            }
            process(observation: obs)
        } catch {
            handleNoObservation()
        }
    }

    // MARK: - Process Vision results

    private func process(observation: VNHumanBodyPoseObservation) {
        guard let points = try? observation.recognizedPoints(.all) else {
            handleNoObservation()
            return
        }

        let profile = activeProfile
        let warningRules = profile.engine.warningRules

        let allJoints: [VNHumanBodyPoseObservation.JointName] = [
            .root, .neck,
            .nose, .leftEye, .rightEye, .leftEar, .rightEar,
            .leftShoulder, .rightShoulder, .leftElbow, .rightElbow, .leftWrist, .rightWrist,
            .leftHip, .rightHip, .leftKnee, .rightKnee, .leftAnkle, .rightAnkle
        ]

        var overlayPoints: [VNHumanBodyPoseObservation.JointName: CGPoint] = [:]
        var trackingPoints: [VNHumanBodyPoseObservation.JointName: CGPoint] = [:]
        var trackingConfidences: [VNHumanBodyPoseObservation.JointName: Float] = [:]
        var requiredJointConfidences: [VNHumanBodyPoseObservation.JointName: Float] = [:]

        for j in allJoints {
            guard let p = points[j] else { continue }
            let mapped = CGPoint(x: CGFloat(p.x), y: 1 - CGFloat(p.y))

            if p.confidence >= warningRules.minOverlayConfidence {
                overlayPoints[j] = mapped
            }
            if p.confidence >= warningRules.minTrackingConfidence {
                trackingPoints[j] = mapped
                trackingConfidences[j] = p.confidence
            }
        }

        for joint in profile.engine.requiredJoints {
            if let confidence = points[joint]?.confidence {
                requiredJointConfidences[joint] = confidence
            }
        }

        let candidatePresent = bodyPresenceCandidate(
            from: trackingPoints,
            requiredJoints: profile.engine.requiredJoints
        )
        let bodyInFrame = updatePresenceState(candidatePresent: candidatePresent)

        let timestamp = CACurrentMediaTime()
        updateTrackingConfidenceSummary(
            requiredJoints: profile.engine.requiredJoints,
            recognizedPoints: points,
            timestamp: timestamp
        )
        updateMovementWarningConfidenceGate(
            confidences: requiredJointConfidences,
            requiredJoints: profile.engine.requiredJoints,
            timestamp: timestamp
        )
        updateTrackingGuidance(now: timestamp, bodyInFrame: bodyInFrame)
        handleTrackingLossProgress(bodyInFrame: bodyInFrame)
#if DEBUG
        refreshMLDebugEngineSnapshot(now: timestamp)
#endif

        if !bodyInFrame {
            if poseWindowBuffer.hasEnoughFrames {
                _ = runSafetyInferenceIfNeeded(timestamp: timestamp)
#if DEBUG
                refreshMLDebugEngineSnapshot(
                    now: timestamp,
                    statusText: "Inference using last valid window"
                )
#endif
            } else {
#if DEBUG
                refreshMLDebugEngineSnapshot(
                    now: timestamp,
                    statusText: "Inference paused due to tracking"
                )
#endif
            }

            DispatchQueue.main.async {
                self.currentPoints = [:]
                self.displayAngle = 0
                self.angleProgress = 0
                self.movementPhase = .start
                self.hint = self.trackingGuidanceBody.isEmpty
                    ? "Stand still while tracking initializes."
                    : self.trackingGuidanceBody
            }
            repAnalyzer.reset()
            return
        }

        appendPoseWindowFrame(
            points: trackingPoints,
            confidences: trackingConfidences,
            timestamp: timestamp
        )
        _ = runSafetyInferenceIfNeeded(timestamp: timestamp)

        var angle: CGFloat = displayAngle
        var hasReliableAngle = false

        if let a = trackingPoints[profile.engine.angleJoints.0],
           let b = trackingPoints[profile.engine.angleJoints.1],
           let c = trackingPoints[profile.engine.angleJoints.2] {

            func px(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x * 1000, y: p.y * 1000) }
            angle = AngleMath.angleAt(b: px(b), a: px(a), c: px(c))
            hasReliableAngle = true
        }

        DispatchQueue.main.async {
            self.currentPoints = overlayPoints
            self.displayAngle = angle

            let target = max(10, profile.engine.angleTargets.targetBand.upperBound)
            self.angleProgress = hasReliableAngle
                ? max(0, min(1, Double(angle / target)))
                : 0

            if hasReliableAngle && angle >= profile.engine.angleTargets.upThreshold {
                self.hint = profile.highHint
            } else if hasReliableAngle {
                self.hint = profile.lowHint
            } else {
                self.hint = "Keep your full body centered so tracking stays accurate."
            }

            if hasReliableAngle {
                self.updateMovementPhase(angle: angle, targets: profile.engine.angleTargets)
            } else {
                self.movementPhase = .start
            }
        }

        if isSessionActive && hasReliableAngle && repResumeGate.allows(sampleAt: timestamp) {
            repAnalyzer.addSample(angle: angle, time: timestamp)
        }
    }

    private func handleNoObservation() {
        let bodyInFrame = updatePresenceState(candidatePresent: false)

        let timestamp = CACurrentMediaTime()
        updateTrackingConfidenceSummaryForNoObservation(
            requiredJoints: activeProfile.engine.requiredJoints,
            timestamp: timestamp
        )
        movementWarningConfidenceGateOpen = false
        requiredJointConfidenceGateStart = nil
        requiredJointsStableSecondsLive = 0
        updateTrackingGuidance(now: timestamp, bodyInFrame: bodyInFrame)
        handleTrackingLossProgress(bodyInFrame: bodyInFrame)
#if DEBUG
        refreshMLDebugEngineSnapshot(now: timestamp)
#endif

        if !bodyInFrame {
            if poseWindowBuffer.hasEnoughFrames {
                _ = runSafetyInferenceIfNeeded(timestamp: timestamp)
#if DEBUG
                refreshMLDebugEngineSnapshot(
                    now: timestamp,
                    statusText: "Inference using last valid window"
                )
#endif
            } else {
#if DEBUG
                refreshMLDebugEngineSnapshot(
                    now: timestamp,
                    statusText: "Inference paused due to tracking"
                )
#endif
            }

            DispatchQueue.main.async {
                self.currentPoints = [:]
                self.displayAngle = 0
                self.angleProgress = 0
                self.movementPhase = .start
                self.hint = self.trackingGuidanceBody.isEmpty
                    ? "Stand still while tracking initializes."
                    : self.trackingGuidanceBody
            }
            repAnalyzer.reset()
        }
    }

    private func updateTrackingConfidenceSummary(
        requiredJoints: [VNHumanBodyPoseObservation.JointName],
        recognizedPoints: [VNHumanBodyPoseObservation.JointName: VNRecognizedPoint],
        timestamp: CFTimeInterval
    ) {
        guard !requiredJoints.isEmpty else { return }

        var confidences: [Float] = []
        confidences.reserveCapacity(requiredJoints.count)
        var missingCount = 0

        for joint in requiredJoints {
            let confidence = recognizedPoints[joint]?.confidence ?? 0
            confidences.append(confidence)
            if confidence < trackingJointPresentThreshold {
                missingCount += 1
            }
        }

        let minConfidence = confidences.min() ?? 0
        let avgConfidence = confidences.reduce(0, +) / Float(max(confidences.count, 1))
        let missingRatio = Float(missingCount) / Float(max(requiredJoints.count, 1))

        trackingConfidenceSamples.append(
            RequiredJointConfidenceSample(
                timestamp: timestamp,
                minConfidence: minConfidence,
                avgConfidence: avgConfidence,
                missingJointRatio: missingRatio,
                missingJointCount: missingCount
            )
        )

        trackingConfidenceSamples = trackingConfidenceSamples.filter {
            timestamp - $0.timestamp <= trackingStatsWindowSeconds
        }

        guard !trackingConfidenceSamples.isEmpty else { return }

        requiredJointsRollingMinConfidence = trackingConfidenceSamples.map(\.minConfidence).min() ?? 0
        requiredJointsRollingAvgConfidence =
            trackingConfidenceSamples.map(\.avgConfidence).reduce(0, +)
            / Float(max(trackingConfidenceSamples.count, 1))
        requiredJointsRollingMissingRatio =
            trackingConfidenceSamples.map(\.missingJointRatio).reduce(0, +)
            / Float(max(trackingConfidenceSamples.count, 1))
        requiredJointsRollingMissingCount = Int(
            round(requiredJointsRollingMissingRatio * Float(requiredJoints.count))
        )
    }

    private func updateTrackingConfidenceSummaryForNoObservation(
        requiredJoints: [VNHumanBodyPoseObservation.JointName],
        timestamp: CFTimeInterval
    ) {
        guard !requiredJoints.isEmpty else { return }

        trackingConfidenceSamples.append(
            RequiredJointConfidenceSample(
                timestamp: timestamp,
                minConfidence: 0,
                avgConfidence: 0,
                missingJointRatio: 1,
                missingJointCount: requiredJoints.count
            )
        )

        trackingConfidenceSamples = trackingConfidenceSamples.filter {
            timestamp - $0.timestamp <= trackingStatsWindowSeconds
        }

        requiredJointsRollingMinConfidence = trackingConfidenceSamples.map(\.minConfidence).min() ?? 0
        requiredJointsRollingAvgConfidence =
            trackingConfidenceSamples.map(\.avgConfidence).reduce(0, +)
            / Float(max(trackingConfidenceSamples.count, 1))
        requiredJointsRollingMissingRatio =
            trackingConfidenceSamples.map(\.missingJointRatio).reduce(0, +)
            / Float(max(trackingConfidenceSamples.count, 1))
        requiredJointsRollingMissingCount = Int(round(requiredJointsRollingMissingRatio * Float(requiredJoints.count)))
    }

    private func trackingDiagnostics(for issueType: TrackingIssueType, now: Date) -> TrackingDiagnostics {
        switch issueType {
        case .ok:
            return TrackingDiagnostics(
                issueType: .ok,
                messageTitle: "",
                messageBody: "",
                recommendedAction: nil,
                confidenceMin: requiredJointsRollingMinConfidence,
                missingJointCount: requiredJointsRollingMissingCount,
                lastUpdatedAt: now
            )
        case .initializing:
            return TrackingDiagnostics(
                issueType: .initializing,
                messageTitle: "Getting ready...",
                messageBody: "Stand still for a moment.",
                recommendedAction: nil,
                confidenceMin: requiredJointsRollingMinConfidence,
                missingJointCount: requiredJointsRollingMissingCount,
                lastUpdatedAt: now
            )
        case .lowLight:
            return TrackingDiagnostics(
                issueType: .lowLight,
                messageTitle: "Too dark",
                messageBody: "Turn on a light or face the light source.",
                recommendedAction: "Turn on a light",
                confidenceMin: requiredJointsRollingMinConfidence,
                missingJointCount: requiredJointsRollingMissingCount,
                lastUpdatedAt: now
            )
        case .outOfFrame:
            return TrackingDiagnostics(
                issueType: .outOfFrame,
                messageTitle: "Re-center in frame",
                messageBody: "Move fully into the frame so tracking can continue.",
                recommendedAction: "Step back 1-2 m",
                confidenceMin: requiredJointsRollingMinConfidence,
                missingJointCount: requiredJointsRollingMissingCount,
                lastUpdatedAt: now
            )
        case .occlusion:
            return TrackingDiagnostics(
                issueType: .occlusion,
                messageTitle: "Keep arms visible",
                messageBody: "Keep shoulders and wrists visible. Avoid covering your arms.",
                recommendedAction: "Uncover arms",
                confidenceMin: requiredJointsRollingMinConfidence,
                missingJointCount: requiredJointsRollingMissingCount,
                lastUpdatedAt: now
            )
        }
    }

    func classifyTrackingIssue(now: Date) -> TrackingIssueType {
        if let sessionStart, now.timeIntervalSince(sessionStart) < trackingInitializationGraceSeconds {
            return .initializing
        }

        if trackingLastGoodWindowAt == nil {
            return .initializing
        }

        if trackingGatePassedInternal {
            return .ok
        }

        let lowMissingRatio = requiredJointsRollingMissingRatio < 0.3
        let poorConfidence = requiredJointsRollingAvgConfidence < 0.35 || requiredJointsRollingMinConfidence < 0.25

        if poorConfidence && lowMissingRatio {
            return .lowLight
        }

        if requiredJointsRollingMissingRatio >= 0.3 {
            return .outOfFrame
        }

        return .occlusion
    }

    private func updateTrackingGuidance(now: CFTimeInterval, bodyInFrame: Bool) {
        let gatePassed = movementWarningConfidenceGateOpen && bodyInFrame
        trackingGatePassedInternal = gatePassed

        let avgConfidence = requiredJointsRollingAvgConfidence
        let minConfidence = requiredJointsRollingMinConfidence
        let missingRatio = requiredJointsRollingMissingRatio
        let missingCount = requiredJointsRollingMissingCount

        if gatePassed {
            trackingLastGoodWindowAt = now
            let nowDate = Date()
            trackingLastGoodDateInternal = nowDate
            trackingIssueTypeInternal = .ok
            let diagnostics = TrackingDiagnostics(
                issueType: .ok,
                messageTitle: "",
                messageBody: "",
                recommendedAction: nil,
                confidenceMin: minConfidence,
                missingJointCount: missingCount,
                lastUpdatedAt: nowDate
            )
            lastTrackingGuidanceUpdateAt = now
            publishTrackingGuidance(
                gatePassed: gatePassed,
                diagnostics: diagnostics,
                lastGoodTime: trackingLastGoodDateInternal,
                avgConfidence: avgConfidence,
                minConfidence: minConfidence,
                missingRatio: missingRatio,
                missingCount: missingCount
            )
            return
        }

        let nowDate = Date()
        let nextIssue = classifyTrackingIssue(now: nowDate)
        if now - lastTrackingGuidanceUpdateAt < trackingGuidanceUpdateIntervalSeconds {
            publishTrackingGuidance(
                gatePassed: gatePassed,
                diagnostics: nil,
                lastGoodTime: trackingLastGoodDateInternal,
                avgConfidence: avgConfidence,
                minConfidence: minConfidence,
                missingRatio: missingRatio,
                missingCount: missingCount
            )
            return
        }

        let diagnostics = trackingDiagnostics(for: nextIssue, now: nowDate)
        trackingIssueTypeInternal = diagnostics.issueType
        lastTrackingGuidanceUpdateAt = now
        publishTrackingGuidance(
            gatePassed: gatePassed,
            diagnostics: diagnostics,
            lastGoodTime: trackingLastGoodDateInternal,
            avgConfidence: avgConfidence,
            minConfidence: diagnostics.confidenceMin,
            missingRatio: missingRatio,
            missingCount: diagnostics.missingJointCount
        )
    }

    private func publishTrackingGuidance(
        gatePassed: Bool,
        diagnostics: TrackingDiagnostics?,
        lastGoodTime: Date?,
        avgConfidence: Float,
        minConfidence: Float,
        missingRatio: Float,
        missingCount: Int
    ) {
        let update = {
            self.trackingGatePassed = gatePassed
            self.trackingAvgConfidenceAcrossRequiredJoints = avgConfidence
            self.trackingMinConfidenceAcrossRequiredJoints = minConfidence
            self.trackingMissingJointRatio = missingRatio
            self.trackingMissingJointCount = missingCount
            self.trackingLastGoodTime = lastGoodTime

            if let diagnostics {
                self.trackingIssueType = diagnostics.issueType
                self.trackingGuidanceTitle = diagnostics.messageTitle
                self.trackingGuidanceBody = diagnostics.messageBody
                self.trackingGuidanceActionLabel = diagnostics.recommendedAction
                self.trackingDiagnostics = diagnostics
            }
        }

        if Thread.isMainThread {
            update()
        } else {
            DispatchQueue.main.async(execute: update)
        }
    }

    private func bodyPresenceCandidate(
        from points: [VNHumanBodyPoseObservation.JointName: CGPoint],
        requiredJoints: [VNHumanBodyPoseObservation.JointName]
    ) -> Bool {
        for joint in requiredJoints where points[joint] == nil {
            return false
        }

        let torsoJoints: [VNHumanBodyPoseObservation.JointName] = [
            .neck, .root, .leftShoulder, .rightShoulder, .leftHip, .rightHip
        ]
        let torsoCount = torsoJoints.reduce(0) { count, joint in
            count + (points[joint] == nil ? 0 : 1)
        }

        guard points.count >= max(minTrackingJoints, requiredJoints.count) else { return false }
        guard torsoCount >= minTorsoJoints else { return false }
        let hasShoulder = points[.leftShoulder] != nil || points[.rightShoulder] != nil
        let hasHip = points[.leftHip] != nil || points[.rightHip] != nil
        guard hasShoulder, hasHip else { return false }

        let xs = points.values.map(\.x)
        let ys = points.values.map(\.y)
        guard let minX = xs.min(),
              let maxX = xs.max(),
              let minY = ys.min(),
              let maxY = ys.max() else {
            return false
        }

        let width = maxX - minX
        let height = maxY - minY
        let area = width * height
        let centerX = (minX + maxX) / 2
        let centerY = (minY + maxY) / 2

        guard width >= minBodyWidth else { return false }
        guard height >= minBodyHeight else { return false }
        guard area >= minBodyArea else { return false }
        guard centerX >= minCenterInset && centerX <= 1 - minCenterInset else { return false }
        guard centerY >= minCenterInset && centerY <= 1 - minCenterInset else { return false }

        return true
    }

    @discardableResult
    private func updatePresenceState(candidatePresent: Bool) -> Bool {
        var nextInFrame = bodyInFrameInternal

        if candidatePresent {
            consecutivePresentFrames += 1
            consecutiveMissingFrames = 0
            if consecutivePresentFrames >= framesToConfirmPresence {
                nextInFrame = true
            }
        } else {
            consecutiveMissingFrames += 1
            consecutivePresentFrames = 0
            if consecutiveMissingFrames >= framesToLosePresence {
                nextInFrame = false
            }
        }

        guard nextInFrame != bodyInFrameInternal else { return nextInFrame }
        bodyInFrameInternal = nextInFrame
        DispatchQueue.main.async {
            self.isBodyInFrame = nextInFrame
        }
        return nextInFrame
    }

    private func handleTrackingLossProgress(bodyInFrame: Bool) {
        let now = CACurrentMediaTime()

        if bodyInFrame {
            trackingLossStartTime = nil
            didWarnTrackingLoss = false
            didAutoPauseTrackingLoss = false

            DispatchQueue.main.async {
                self.trackingLossDuration = 0
                self.recenterOverlayVisible = false
            }
            return
        }

        if trackingLossStartTime == nil {
            trackingLossStartTime = now
        }

        let elapsed = now - (trackingLossStartTime ?? now)
        DispatchQueue.main.async {
            self.trackingLossDuration = elapsed
        }

        if let sessionStart, Date().timeIntervalSince(sessionStart) < trackingInitializationGraceSeconds {
            DispatchQueue.main.async {
                self.recenterOverlayVisible = false
            }
            return
        }

        guard elapsed >= trackingLossIgnoreSeconds else { return }

        DispatchQueue.main.async {
            self.recenterOverlayVisible = true
        }

        if !didWarnTrackingLoss {
            didWarnTrackingLoss = true
            recordWarning(.outOfFrame, source: .tracking, timestamp: now)
            recordTrackingLossTimestamp(Date())
            let guidance = trackingDiagnostics(for: trackingIssueTypeInternal, now: Date())
            DispatchQueue.main.async {
                self.hint = guidance.messageBody
            }
            if isSessionActive {
                speak(guidance.messageBody)
            }
        }

        if elapsed >= trackingLossPauseSeconds, !didAutoPauseTrackingLoss {
            didAutoPauseTrackingLoss = true
            if isSessionActive {
                pauseTracking(reason: .outOfFrameAuto, speakMessage: false)
                let guidance = trackingDiagnostics(for: trackingIssueTypeInternal, now: Date())
                DispatchQueue.main.async {
                    self.hint = guidance.messageBody
                }
                speak(guidance.messageBody)
            }
        }
    }

    private func updateMovementPhase(angle: CGFloat, targets: AngleTargets) {
        let up = targets.upThreshold
        let down = targets.downThreshold

        let increasing = angle > lastAngle + 2
        let decreasing = angle < lastAngle - 2

        var next = movementPhase

        if !isSessionActive {
            next = .start
        } else if angle < down {
            next = .start
        } else if targets.holdBand.contains(angle) || angle >= up - 4 {
            next = .holding
        } else if increasing {
            next = .raising
        } else if decreasing {
            next = .lowering
        }

        movementPhase = next
        lastAngle = angle
    }

    // MARK: - ML temporal safety

    private func appendPoseWindowFrame(
        points: [VNHumanBodyPoseObservation.JointName: CGPoint],
        confidences: [VNHumanBodyPoseObservation.JointName: Float],
        timestamp: TimeInterval
    ) {
        var frameJoints: [VNHumanBodyPoseObservation.JointName: PoseJointSample] = [:]
        frameJoints.reserveCapacity(points.count)

        for (joint, point) in points {
            let confidence = confidences[joint] ?? 0
            frameJoints[joint] = PoseJointSample(
                x: point.x,
                y: point.y,
                confidence: confidence
            )
        }

        poseWindowBuffer.append(timestamp: timestamp, joints: frameJoints)
    }

    @discardableResult
    private func runSafetyInferenceIfNeeded(timestamp: TimeInterval) -> Bool {
        guard poseWindowBuffer.hasEnoughFrames else {
#if DEBUG
            refreshMLDebugEngineSnapshot(now: timestamp, statusText: "Inference waiting for enough frames")
#endif
            return false
        }
        guard (timestamp - lastInferenceTime) >= inferenceIntervalSeconds else {
#if DEBUG
            refreshMLDebugEngineSnapshot(now: timestamp)
#endif
            return false
        }
        lastInferenceTime = timestamp

        guard let window = poseWindowBuffer.makeWindow() else {
#if DEBUG
            refreshMLDebugEngineSnapshot(now: timestamp, statusText: "Inference waiting for window")
#endif
            return false
        }

        let prediction = struggleClassifier.predict(window: window)
        var policyEvent: StruggleHysteresisEvent?
        if prediction.source == .model {
            policyEvent = hysteresisPolicy.consume(prediction: prediction, timestamp: timestamp)
        }

#if DEBUG
        let debugState = hysteresisPolicy.debugState(at: timestamp)
        refreshMLDebugEngineSnapshot(now: timestamp, statusText: "Inference active")
        if (timestamp - lastMLLogTime) >= 1.0 {
            print(
                String(
                    format: "[ML] tick src=%@ label=%@ conf=%.2f frames=%d u=%.1fs s=%.1fs clear=%.1fs",
                    prediction.source.rawValue,
                    prediction.label.rawValue,
                    prediction.confidence,
                    poseWindowBuffer.frameCount,
                    debugState.unsafeSustainElapsed,
                    debugState.struggleSustainElapsed,
                    debugState.clearOkElapsed
                )
            )
            lastMLLogTime = timestamp
        }
#endif

        DispatchQueue.main.async {
            self.mlCurrentPrediction = prediction
#if DEBUG
            self.mlDebugText = String(
                format: "ML %@ %@ %.2f",
                prediction.source.rawValue.uppercased(),
                prediction.label.rawValue,
                prediction.confidence
            )
            self.mlDebugSustainText = String(
                format: "u:%.1fs s:%.1fs clear:%.1fs",
                debugState.unsafeSustainElapsed,
                debugState.struggleSustainElapsed,
                debugState.clearOkElapsed
            )
            self.mlDebugInferenceStatusText = "Inference active"
#endif
        }

        guard let event = policyEvent else { return true }

        switch event {
        case let .triggerPause(label, sustainedDuration):
            triggerSafetyPause(
                label: label,
                confidence: prediction.confidence,
                sustainedDuration: sustainedDuration
            )
        case .clearPause:
            markSafetyClearanceReady()
        }
        return true
    }

    private func makePauseTriggerContext(label: StruggleLabel, confidence: Float) -> PauseTriggerContext {
        PauseTriggerContext(
            triggerId: UUID().uuidString,
            triggeredAt: Date(),
            modelLabel: label,
            confidencePeak: confidence
        )
    }

    private func clearPauseTriggerContext() {
        currentPauseTrigger = nil
    }

    private func updatePauseTriggerPeak(_ confidence: Float) {
        guard var trigger = currentPauseTrigger else { return }
        trigger.confidencePeak = max(trigger.confidencePeak, confidence)
        currentPauseTrigger = trigger
    }

    private func triggerSafetyPause(
        label: StruggleLabel,
        confidence: Float,
        sustainedDuration: TimeInterval
    ) {
        guard Thread.isMainThread else {
            ensureMain { [weak self] in
                self?.triggerSafetyPause(
                    label: label,
                    confidence: confidence,
                    sustainedDuration: sustainedDuration
                )
            }
            return
        }

        if currentPauseTrigger != nil {
            updatePauseTriggerPeak(confidence)
            return
        }

        guard safetyPauseState == nil else { return }

        let trigger = makePauseTriggerContext(label: label, confidence: confidence)
        currentPauseTrigger = trigger

        if isSessionActive {
            pauseTracking(reason: .other, speakMessage: false)
        }

        let reason = safetyPauseReason(for: label)
        let state = SafetyPauseState(
            label: label,
            confidence: confidence,
            reasonText: reason,
            triggeredAt: Date(),
            sustainedDurationMs: Int(sustainedDuration * 1000),
            restSecondsRemaining: 0,
            hasStartedRestCountdown: false,
            clearanceReady: false,
            canResume: false
        )
        safetyPauseState = state

        speak("Paused for safety. Take a short rest before continuing.")
        sendAutoPauseEvent(
            label: label,
            confidence: confidence,
            sustainedDurationMs: Int(sustainedDuration * 1000),
            trigger: trigger
        )
    }

    private func markSafetyClearanceReady() {
        guard Thread.isMainThread else {
            ensureMain { [weak self] in self?.markSafetyClearanceReady() }
            return
        }

        guard var state = safetyPauseState else {
            clearPauseTriggerContext()
            return
        }
        state.clearanceReady = true
        if state.hasStartedRestCountdown && state.restSecondsRemaining <= 0 {
            state.canResume = true
        }
        safetyPauseState = state
        clearPauseTriggerContext()
    }

    private func startSafetyRestCountdown(seconds: Int) {
        guard var state = safetyPauseState else { return }
        clearSafetyRestTimer()

        state.hasStartedRestCountdown = true
        state.restSecondsRemaining = max(0, seconds)
        state.canResume = false
        DispatchQueue.main.async {
            self.safetyPauseState = state
        }

        safetyRestTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] timer in
            guard let self, var localState = self.safetyPauseState else {
                timer.invalidate()
                return
            }

            if localState.restSecondsRemaining > 0 {
                localState.restSecondsRemaining -= 1
            }

            if localState.restSecondsRemaining <= 0 {
                timer.invalidate()
                self.safetyRestTimer = nil
                localState.restSecondsRemaining = 0
                localState.canResume = localState.clearanceReady
            }

            DispatchQueue.main.async {
                self.safetyPauseState = localState
            }
        }
    }

    private func clearSafetyRestTimer() {
        safetyRestTimer?.invalidate()
        safetyRestTimer = nil
    }

    private func resumeFromSafetyPause() {
        guard safetyPauseState != nil else { return }

        clearSafetyRestTimer()
        safetyPauseState = nil
        latestSafetyPainReport = nil
        clearPauseTriggerContext()
        hysteresisPolicy.markResumed()
        repAnalyzer.reset()
        repResumeGate.arm(after: CACurrentMediaTime())
        movementPhase = pausedMovementPhase
        resumeTracking()
    }

    private func resetMLRuntime(clearPauseOverlay: Bool) {
        clearSafetyRestTimer()
        poseWindowBuffer.reset()
        hysteresisPolicy.reset()
        lastInferenceTime = 0
        latestSafetyPainReport = nil
        clearPauseTriggerContext()
#if DEBUG
        lastMLLogTime = 0
        refreshMLDebugEngineSnapshot(now: CACurrentMediaTime())
#endif

        if clearPauseOverlay {
            safetyPauseState = nil
        }

        if !isMLModelAvailable {
            mlCurrentPrediction = .unavailable
#if DEBUG
            mlDebugText = "ML unavailable (rule fallback)"
            mlDebugSustainText = "u:0.0s s:0.0s clear:0.0s"
            mlDebugInferenceStatusText = "Model unavailable (rule fallback)"
#endif
        } else {
#if DEBUG
            mlDebugInferenceStatusText = "Waiting for inference ticks"
#endif
        }
    }

    private func safetyPauseReason(for label: StruggleLabel) -> String {
        switch label {
        case .unsafe:
            return "Your movement looks unstable right now."
        case .struggle:
            return "You seem to be struggling to complete the movement."
        case .ok:
            return "Let's reset your movement."
        }
    }

    private func estimateRomDropPercent() -> Double? {
        guard displayAngle > 0 else { return nil }
        let target = Double(activeProfile.engine.angleTargets.targetBand.lowerBound)
        guard target > 0 else { return nil }
        let drop = max(0, ((target - Double(displayAngle)) / target) * 100)
        return min(drop, 100)
    }

    private func sendAutoPauseEvent(
        label: StruggleLabel,
        confidence: Float,
        sustainedDurationMs: Int,
        trigger: PauseTriggerContext
    ) {
        let payload = TherapistAutoPauseEventPayload(
            patientId: patientId,
            sessionId: sessionId,
            exerciseId: exercise.eventId,
            timestamp: Date(),
            planVersion: planVersion,
            eventType: "AUTO_PAUSE",
            modelLabel: label.rawValue,
            modelConfidence: confidence,
            sustainedDurationMs: sustainedDurationMs,
            summaryMetrics: AutoPauseSummaryMetrics(
                repsCompleted: reps,
                romDropPercent: estimateRomDropPercent(),
                warningCounts: warningCountsAsStringKeys()
            ),
            userPainReport: latestSafetyPainReport?.rawValue
        )
        TherapistEventSender.shared.sendAutoPauseEvent(payload)
        print("[ML] AUTO_PAUSE event sent triggerId=\(trigger.triggerId) label=\(label.rawValue)")

        // Keep a local JSONL log for therapist review even if network is unavailable.
        let fallbackPainEvent = TherapistPainEvent(
            id: UUID().uuidString,
            sessionId: sessionId,
            exerciseName: activeProfile.name,
            timestamp: Date(),
            level: label.rawValue.lowercased(),
            reason: "AUTO_PAUSE \(label.rawValue)",
            warningSnapshot: warningCountsAsStringKeys()
        )
        painEventsInternal.append(fallbackPainEvent)
    }

    // MARK: - Logging and risk handling

    private func beginSessionLogIfNeeded() {
        guard !hasActiveSessionLog else {
            completionStatusInternal = .inProgress
            publishCompletionStatus()
            return
        }

        hasActiveSessionLog = true
        sessionId = UUID().uuidString
        sessionStartedAt = Date()
        warningCountsInternal = [:]
        pauseTimesInternal = []
        trackingLossTimesInternal = []
        painEventsInternal = []
        completionStatusInternal = .inProgress

        publishWarningCounts()
        DispatchQueue.main.async {
            self.pauseTimestamps = []
            self.trackingLossTimestamps = []
        }
        publishCompletionStatus()

        resetRiskEvaluationState()
    }

    private func finalizeSessionLog() {
        guard hasActiveSessionLog else { return }

        let record = SessionReviewRecord(
            id: UUID().uuidString,
            sessionId: sessionId,
            exerciseName: activeProfile.name,
            startedAt: sessionStartedAt,
            endedAt: Date(),
            completionStatus: completionStatusInternal.rawValue,
            warningCountsByType: warningCountsAsStringKeys(),
            pauseTimestamps: pauseTimesInternal,
            trackingLossTimestamps: trackingLossTimesInternal,
            painEvents: painEventsInternal,
            completedReps: reps,
            targetReps: targetReps
        )

        SessionReviewStore.shared.append(record)

        DispatchQueue.main.async {
            self.lastSessionReview = record
        }

        hasActiveSessionLog = false
    }

    private func warningCountsAsStringKeys() -> [String: Int] {
        var output: [String: Int] = [:]
        for (key, value) in warningCountsInternal {
            output[key.rawValue] = value
        }
        return output
    }

    private func publishWarningCounts() {
        let counts = warningCountsAsStringKeys()
        DispatchQueue.main.async {
            self.warningCountsByType = counts
        }
    }

    private func publishCompletionStatus() {
        let status = completionStatusInternal
        DispatchQueue.main.async {
            self.completionStatus = status
        }
    }

    private func recordWarning(
        _ type: WarningType,
        source: WarningSource,
        timestamp: CFTimeInterval = CACurrentMediaTime(),
        severity: MovementWarningSeverity? = nil
    ) {
        warningCountsInternal[type, default: 0] += 1

        switch source {
        case .tracking:
            trackingWarningCountsInternal[type, default: 0] += 1
            recentTrackingWarningEvents.append(TrackingWarningEvent(timestamp: timestamp, type: type))
        case .movement:
            movementWarningCountsInternal[type, default: 0] += 1
            recentMovementWarningEvents.append(
                MovementWarningEvent(timestamp: timestamp, type: type, severity: severity ?? .low)
            )
        }

        pruneWarningEvents(now: timestamp)
        publishWarningCounts()
#if DEBUG
        refreshMLDebugEngineSnapshot(now: timestamp)
#endif
    }

    private func recordPauseTimestamp(_ date: Date) {
        pauseTimesInternal.append(date)
        DispatchQueue.main.async {
            self.pauseTimestamps = self.pauseTimesInternal
        }
    }

    private func recordTrackingLossTimestamp(_ date: Date) {
        trackingLossTimesInternal.append(date)
        DispatchQueue.main.async {
            self.trackingLossTimestamps = self.trackingLossTimesInternal
        }
    }

    private func pruneWarningEvents(now: CFTimeInterval) {
        recentTrackingWarningEvents = recentTrackingWarningEvents.filter {
            now - $0.timestamp <= warningRollingWindowSeconds
        }
        recentMovementWarningEvents = recentMovementWarningEvents.filter {
            now - $0.timestamp <= warningRollingWindowSeconds
        }
    }

    private func applyMovementRiskDecay(now: CFTimeInterval) {
        if lastMovementRiskDecayTime <= 0 {
            lastMovementRiskDecayTime = now
            return
        }

        let elapsed = now - lastMovementRiskDecayTime
        guard elapsed >= movementRiskDecayStepSeconds else { return }

        let steps = Int(elapsed / movementRiskDecayStepSeconds)
        movementRiskScore = max(0, movementRiskScore - steps)
        lastMovementRiskDecayTime += Double(steps) * movementRiskDecayStepSeconds
    }

    private func movementSeverity(for warning: WarningType, rep: RepMetrics) -> MovementWarningSeverity {
        if rep.score <= 35 {
            return .high
        }

        if warning == .unstableHold && rep.score <= 45 {
            return .high
        }

        switch warning {
        case .lowRange, .unstableHold:
            return .medium
        case .tooFast, .tooSlow:
            return rep.score <= 50 ? .medium : .low
        case .highRange:
            return .low
        case .outOfFrame:
            return .low
        }
    }

    private func updateMovementWarningConfidenceGate(
        confidences: [VNHumanBodyPoseObservation.JointName: Float],
        requiredJoints: [VNHumanBodyPoseObservation.JointName],
        timestamp: CFTimeInterval
    ) {
        let confidenceThreshold = effectiveMovementWarningConfidenceThreshold
        let stableSecondsThreshold = effectiveMovementWarningStableSeconds

        let requiredConfidences = requiredJoints.compactMap { confidences[$0] }
        requiredJointsMinConfidenceLive = requiredConfidences.min() ?? 0

        let hasReliableConfidence = requiredJoints.allSatisfy { joint in
            guard let confidence = confidences[joint] else { return false }
            return confidence >= confidenceThreshold
        }

        if hasReliableConfidence {
            if requiredJointConfidenceGateStart == nil {
                requiredJointConfidenceGateStart = timestamp
            }
            let elapsed = timestamp - (requiredJointConfidenceGateStart ?? timestamp)
            requiredJointsStableSecondsLive = elapsed
            movementWarningConfidenceGateOpen = elapsed >= stableSecondsThreshold
        } else {
            requiredJointConfidenceGateStart = nil
            movementWarningConfidenceGateOpen = false
            requiredJointsStableSecondsLive = 0
        }
    }

    private func resetRiskEvaluationState(now: CFTimeInterval = CACurrentMediaTime()) {
        trackingWarningCountsInternal = [:]
        movementWarningCountsInternal = [:]
        recentTrackingWarningEvents = []
        recentMovementWarningEvents = []
        movementRiskScore = 0
        consecutiveRiskThresholdWindows = 0
        lastMovementRiskDecayTime = now
        requiredJointConfidenceGateStart = nil
        movementWarningConfidenceGateOpen = false
        requiredJointsMinConfidenceLive = 0
        requiredJointsStableSecondsLive = 0
        lastPainPromptTime = -10_000

#if DEBUG
        refreshMLDebugEngineSnapshot(now: now)
#endif
    }

    private func makeDebugRiskLine(now: CFTimeInterval) -> String {
        applyMovementRiskDecay(now: now)
        pruneWarningEvents(now: now)
        let trackingCount = recentTrackingWarningEvents.count
        let movementCount = recentMovementWarningEvents.count
        let cooldownRemaining: Int
        if lastPainPromptTime < 0 {
            cooldownRemaining = 0
        } else {
            cooldownRemaining = max(
                0,
                Int(ceil(effectivePainCheckCooldownSeconds - (now - lastPainPromptTime)))
            )
        }

        return "risk:\(movementRiskScore) track10s:\(trackingCount) move10s:\(movementCount) cooldown:\(cooldownRemaining)s"
    }

    private func makeDebugGateLine() -> String {
        let gate = movementWarningConfidenceGateOpen ? "true" : "false"
        let lastTypes = recentMovementWarningTypesString()
        return String(
            format: "gate:%@ minConf:%.2f stable:%.1fs lastMove:%@",
            gate,
            requiredJointsMinConfidenceLive,
            requiredJointsStableSecondsLive,
            lastTypes
        )
    }

    private func makeDebugTrackingLine(now: CFTimeInterval) -> String {
        let issue = trackingIssueTypeInternal.rawValue
        let avgConf = requiredJointsRollingAvgConfidence
        let missingRatio = requiredJointsRollingMissingRatio
        let lastGoodAgeString: String
        if let lastGood = trackingLastGoodWindowAt {
            lastGoodAgeString = String(format: "%.1f", max(0, now - lastGood))
        } else {
            lastGoodAgeString = "--"
        }

        return String(
            format: "track %@ avg:%.2f miss:%.2f goodAge:%@",
            issue,
            avgConf,
            missingRatio,
            lastGoodAgeString
        )
    }

    private func recentMovementWarningTypesString() -> String {
        let ordered = recentMovementWarningEvents.sorted { $0.timestamp > $1.timestamp }
        var seen: Set<WarningType> = []
        var names: [String] = []

        for event in ordered {
            if seen.insert(event.type).inserted {
                names.append(event.type.rawValue)
            }
            if names.count >= 5 {
                break
            }
        }

        return names.isEmpty ? "-" : names.joined(separator: ",")
    }

    private func evaluateRiskPatterns(using rep: RepMetrics) {
        let now = CACurrentMediaTime()

        let movementWarnings = Set(
            rep.warnings.filter {
                $0 == .lowRange || $0 == .highRange || $0 == .tooFast || $0 == .tooSlow || $0 == .unstableHold
            }
        )
        let events = movementWarnings.map { warning in
            (type: warning, severity: movementSeverity(for: warning, rep: rep))
        }

        evaluateMovementRiskEvents(events: events, now: now, bypassConfidenceGate: false)
    }

    private func evaluateMovementRiskEvents(
        events: [(type: WarningType, severity: MovementWarningSeverity)],
        now: CFTimeInterval,
        bypassConfidenceGate: Bool
    ) {
        applyMovementRiskDecay(now: now)
        pruneWarningEvents(now: now)

        guard !events.isEmpty else {
            consecutiveRiskThresholdWindows = 0
#if DEBUG
            refreshMLDebugEngineSnapshot(now: now)
#endif
            return
        }

        let gatePassed = bypassConfidenceGate || movementWarningConfidenceGateOpen
        guard gatePassed else {
            consecutiveRiskThresholdWindows = 0
#if DEBUG
            refreshMLDebugEngineSnapshot(now: now, statusText: "Movement risk gated (confidence)")
#endif
            return
        }

        var merged: [WarningType: MovementWarningSeverity] = [:]
        for event in events {
            if let existing = merged[event.type], existing.riskPoints >= event.severity.riskPoints {
                continue
            }
            merged[event.type] = event.severity
        }

        var highSeverityDetected = false
        for (warningType, severity) in merged {
            recordWarning(
                warningType,
                source: .movement,
                timestamp: now,
                severity: severity
            )
            movementRiskScore += severity.riskPoints
            if severity == .high {
                highSeverityDetected = true
            }
        }

        if movementRiskScore >= movementRiskScoreThreshold {
            consecutiveRiskThresholdWindows += 1
        } else {
            consecutiveRiskThresholdWindows = 0
        }

        if highSeverityDetected {
            triggerPainCheckIfNeeded(
                reason: "A high-risk movement pattern was detected. Are you feeling pain?",
                now: now
            )
            consecutiveRiskThresholdWindows = 0
            return
        }

        if consecutiveRiskThresholdWindows >= 2 {
            triggerPainCheckIfNeeded(
                reason: "Repeated movement risk was detected. Are you feeling pain?",
                now: now
            )
            consecutiveRiskThresholdWindows = 0
        }

#if DEBUG
        refreshMLDebugEngineSnapshot(now: now)
#endif
    }

    private func triggerPainCheckIfNeeded(reason: String, now: CFTimeInterval) {
        guard pendingPainCheck == nil else { return }
        guard (now - lastPainPromptTime) >= effectivePainCheckCooldownSeconds else { return }
        if let pausedAt = lastTrackingPausedAt, Date().timeIntervalSince(pausedAt) < 3.0 {
            return
        }

        lastPainPromptTime = now

        DispatchQueue.main.async {
            self.pendingPainCheck = PainCheckPrompt(reason: reason, triggeredAt: Date())
        }

        speak("Quick pain check. Let me know if you are feeling pain.")
#if DEBUG
        refreshMLDebugEngineSnapshot(now: now)
#endif
    }

    private func resetPresenceAndTrackingLossState() {
        isBodyInFrame = false
        bodyInFrameInternal = false
        consecutivePresentFrames = 0
        consecutiveMissingFrames = 0

        trackingLossStartTime = nil
        didWarnTrackingLoss = false
        didAutoPauseTrackingLoss = false
        requiredJointConfidenceGateStart = nil
        movementWarningConfidenceGateOpen = false
        trackingGatePassed = false
        trackingGatePassedInternal = false
        trackingConfidenceSamples.removeAll()
        requiredJointsRollingMinConfidence = 0
        requiredJointsRollingAvgConfidence = 0
        requiredJointsRollingMissingRatio = 1
        requiredJointsRollingMissingCount = 0
        trackingIssueType = .initializing
        trackingIssueTypeInternal = .initializing
        trackingGuidanceTitle = "Getting ready..."
        trackingGuidanceBody = "Stand still for a moment."
        trackingGuidanceActionLabel = nil
        trackingLastGoodTime = nil
        trackingLastGoodDateInternal = nil
        trackingDiagnostics = TrackingDiagnostics(
            issueType: .initializing,
            messageTitle: "Getting ready...",
            messageBody: "Stand still for a moment.",
            recommendedAction: nil,
            confidenceMin: 0,
            missingJointCount: 0,
            lastUpdatedAt: Date()
        )
        trackingAvgConfidenceAcrossRequiredJoints = 0
        trackingMinConfidenceAcrossRequiredJoints = 0
        trackingMissingJointRatio = 1
        trackingMissingJointCount = 0
        trackingLastGoodWindowAt = nil
        lastTrackingGuidanceUpdateAt = 0

        recenterOverlayVisible = false
        trackingLossDuration = 0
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
            phrase = basePrefix + (correctionPhrases.randomElement() ?? "Take it slower and focus on control.")
        }

        speak(phrase)
    }

    private func speak(_ text: String) {
        guard voiceOn else { return }

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let now = CACurrentMediaTime()
        if now - lastSpokenTime < speechCooldown { return }
        lastSpokenTime = now

        OpenAIVoiceService.shared.speak(trimmed)
    }
}
