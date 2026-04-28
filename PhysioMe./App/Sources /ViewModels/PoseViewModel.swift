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
import simd

// MARK: - Exercises for the UI

enum Exercise: CaseIterable {
    case shoulderRaise, sitToStand, heelRaise, deepSquat, activeStraightLegRaise

    var displayName: String {
        switch self {
        case .shoulderRaise: return "Shoulder Raise"
        case .sitToStand:    return "Sit-to-Stand"
        case .heelRaise:     return "Heel Raise"
        case .deepSquat: return "Deep Squat"
        case .activeStraightLegRaise: return "Active Straight Leg Raise"
        }
    }

    var eventId: String {
        switch self {
        case .shoulderRaise: return "ex_shoulder_raise"
        case .sitToStand: return "ex_sit_to_stand"
        case .heelRaise: return "ex_heel_raise"
        case .deepSquat: return "ex_deep_squat"
        case .activeStraightLegRaise: return "ex_active_straight_leg_raise"
        }
    }

    var defaultCameraZoomFactor: CGFloat {
        switch self {
        case .shoulderRaise:
            return 1.7
        case .deepSquat:
            return 1.3
        case .activeStraightLegRaise:
            return 1.4
        case .sitToStand, .heelRaise:
            return 1.4
        }
    }
}

enum ExerciseSide: String, CaseIterable, Codable {
    case left
    case right

    var displayName: String {
        rawValue.capitalized
    }
}

enum ReferencePoseStyle {
    case shoulderRaise
    case sitToStand
    case heelRaise
    case deepSquat
    case activeStraightLegRaise
}

enum AlignmentGuideStyle {
    case standing
    case squat
    case supine
}

struct AlignmentTip: Equatable {
    let icon: String
    let text: String
    let highlightThreshold: Double
}

struct ExerciseAlignmentConfig {
    let joints: [VNHumanBodyPoseObservation.JointName]
    let guideStyle: AlignmentGuideStyle
    let initialFeedback: String
    let midFeedback: String
    let highFeedback: String
    let confirmedFeedback: String
    let lowStatus: String
    let midStatus: String
    let highStatus: String
    let progressPrompt: String
    let confirmedPrompt: String
    let tips: [AlignmentTip]
}

struct ExerciseStepDefinition: Identifiable, Equatable {
    let id: Int
    let instruction: String
    let focusArea: String
    let duration: String
}

// MARK: - Parameterized engine

enum WarningType: String, CaseIterable, Codable {
    case lowRange = "low_range"
    case highRange = "high_range"
    case tooFast = "too_fast"
    case tooSlow = "too_slow"
    case unstableHold = "unstable_hold"
    case asymmetry = "asymmetry"
    case trunkCompensation = "trunk_compensation"
    case kneeBent = "knee_bent"
    case unstableBase = "unstable_base"
    case outOfFrame = "out_of_frame"
}

enum PauseReason: String, Codable {
    case manual = "manual"
    case gesture = "gesture"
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

struct PauseActionSheetRequest: Identifiable, Equatable {
    let id = UUID()
    let source: PauseActionSheetSource
}

struct AngleTargets {
    let upThreshold: CGFloat
    let downThreshold: CGFloat
    let targetBand: ClosedRange<CGFloat>
    let holdBand: ClosedRange<CGFloat>
}

enum RepCompletionStyle {
    case atPeak
    case returnToStart
}

struct RepRules {
    let requiredHoldSeconds: CFTimeInterval
    let minimumTravelDegrees: CGFloat
    let startTolerance: CGFloat
    let completionStyle: RepCompletionStyle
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

enum MovementMetricKind {
    case shoulderRaise
    case sitToStand
    case heelRaise
    case deepSquat
    case activeStraightLegRaise
}

struct ExerciseQualityRules {
    let asymmetryTolerance: CGFloat
    let torsoLeanTolerance: CGFloat
    let baseInstabilityTolerance: CGFloat
    let kneeStraightMinimumAngle: CGFloat
    let supportLimbLiftTolerance: CGFloat
    let pelvisDriftTolerance: CGFloat
    let sideSelectionActivationAngle: CGFloat
}

enum DeepSquatDifficultyBand: String, CaseIterable, Codable {
    case beginner
    case standard
    case advanced
}

struct DeepSquatDepthThresholds {
    let deepEnoughKneeFlexion: CGFloat
    let deepEnoughHipDropNorm: CGFloat
    let torsoLeanLimit: CGFloat
}

struct DeepSquatConfig {
    let requiredJoints: [VNHumanBodyPoseObservation.JointName]
    let optionalJoints: [VNHumanBodyPoseObservation.JointName]
    let minimumJointConfidence: Float
    let minimumAverageConfidence: Float
    let minimumValidFramesBeforeStateChange: Int
    let baselineFrameCount: Int
    let startStableFrames: Int
    let descentMovementFrames: Int
    let bottomStableFrames: Int
    let ascentMovementFrames: Int
    let returnStableFrames: Int
    let startMaxKneeFlexion: CGFloat
    let startMaxHipDropNorm: CGFloat
    let startMaxTorsoLeanDegrees: CGFloat
    let startMaxKneeFlexionDiff: CGFloat
    let descentMinKneeFlexion: CGFloat
    let descentMinHipDropNorm: CGFloat
    let bottomMaxKneeFlexionDiff: CGFloat
    let bottomMaxAnkleXDriftNorm: CGFloat
    let bottomMaxAnkleYShiftNorm: CGFloat
    let excellentDepthKneeFlexion: CGFloat
    let excellentDepthHipDropNorm: CGFloat
    let excellentDepthTorsoLean: CGFloat
    let ascentKneeFlexionDropFromBottom: CGFloat
    let completionMaxKneeFlexion: CGFloat
    let completionMaxHipDropNorm: CGFloat
    let completionMaxTorsoLeanDegrees: CGFloat
    let noRepMinHipDropNorm: CGFloat
    let minRepDuration: CFTimeInterval
    let maxRepDuration: CFTimeInterval
    let lowerMoreKneeFlexionBand: ClosedRange<CGFloat>
    let lowerMoreHipDropBand: ClosedRange<CGFloat>
    let torsoLeanWarning: CGFloat
    let torsoLeanMedium: CGFloat
    let torsoLeanHigh: CGFloat
    let symmetryWarningFrames: Int
    let ankleInstabilityFrames: Int
    let bottomTooLongSeconds: CFTimeInterval
    let difficultyThresholds: [DeepSquatDifficultyBand: DeepSquatDepthThresholds]

    static let standard = DeepSquatConfig(
        requiredJoints: [
            .leftHip, .rightHip,
            .leftKnee, .rightKnee,
            .leftAnkle, .rightAnkle,
            .leftShoulder, .rightShoulder
        ],
        optionalJoints: [.neck, .root],
        minimumJointConfidence: 0.35,
        minimumAverageConfidence: 0.50,
        minimumValidFramesBeforeStateChange: 3,
        baselineFrameCount: 12,
        startStableFrames: 6,
        descentMovementFrames: 2,
        bottomStableFrames: 3,
        ascentMovementFrames: 2,
        returnStableFrames: 4,
        startMaxKneeFlexion: 20,
        startMaxHipDropNorm: 0.04,
        startMaxTorsoLeanDegrees: 20,
        startMaxKneeFlexionDiff: 12,
        descentMinKneeFlexion: 35,
        descentMinHipDropNorm: 0.08,
        bottomMaxKneeFlexionDiff: 15,
        bottomMaxAnkleXDriftNorm: 0.10,
        bottomMaxAnkleYShiftNorm: 0.06,
        excellentDepthKneeFlexion: 110,
        excellentDepthHipDropNorm: 0.26,
        excellentDepthTorsoLean: 30,
        ascentKneeFlexionDropFromBottom: 12,
        completionMaxKneeFlexion: 25,
        completionMaxHipDropNorm: 0.06,
        completionMaxTorsoLeanDegrees: 22,
        noRepMinHipDropNorm: 0.18,
        minRepDuration: 0.6,
        maxRepDuration: 8.0,
        lowerMoreKneeFlexionBand: 70...99,
        lowerMoreHipDropBand: 0.15...0.21,
        torsoLeanWarning: 35,
        torsoLeanMedium: 45,
        torsoLeanHigh: 55,
        symmetryWarningFrames: 3,
        ankleInstabilityFrames: 5,
        bottomTooLongSeconds: 2.5,
        difficultyThresholds: [
            .beginner: DeepSquatDepthThresholds(
                deepEnoughKneeFlexion: 90,
                deepEnoughHipDropNorm: 0.18,
                torsoLeanLimit: 40
            ),
            .standard: DeepSquatDepthThresholds(
                deepEnoughKneeFlexion: 100,
                deepEnoughHipDropNorm: 0.22,
                torsoLeanLimit: 35
            ),
            .advanced: DeepSquatDepthThresholds(
                deepEnoughKneeFlexion: 110,
                deepEnoughHipDropNorm: 0.26,
                torsoLeanLimit: 30
            )
        ]
    )

    func thresholds(for band: DeepSquatDifficultyBand) -> DeepSquatDepthThresholds {
        difficultyThresholds[band] ?? difficultyThresholds[.standard]!
    }
}

struct ExerciseEngineConfig {
    let movementKind: MovementMetricKind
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
    let qualityRules: ExerciseQualityRules
}

struct ExerciseProfile {
    let name: String
    let lowHint: String
    let highHint: String
    let sessionSteps: [ExerciseStepDefinition]
    let referencePoseStyle: ReferencePoseStyle
    let alignment: ExerciseAlignmentConfig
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
                sessionSteps: [
                    ExerciseStepDefinition(
                        id: 1,
                        instruction: "Stand relaxed with your feet shoulder-width apart.",
                        focusArea: "Starting Position",
                        duration: "Hold for 2 seconds"
                    ),
                    ExerciseStepDefinition(
                        id: 2,
                        instruction: "Slowly raise your arm forward to shoulder height.",
                        focusArea: "Upward Movement",
                        duration: "3 seconds"
                    ),
                    ExerciseStepDefinition(
                        id: 3,
                        instruction: "Hold your arm steady at shoulder height.",
                        focusArea: "Hold Position",
                        duration: "2 seconds"
                    ),
                    ExerciseStepDefinition(
                        id: 4,
                        instruction: "Gently lower your arm back to the starting position.",
                        focusArea: "Downward Movement",
                        duration: "3 seconds"
                    )
                ],
                referencePoseStyle: .shoulderRaise,
                alignment: ExerciseAlignmentConfig(
                    joints: [.neck, .root, .leftShoulder, .rightShoulder, .leftHip, .rightHip],
                    guideStyle: .standing,
                    initialFeedback: "Step into view and position yourself in the frame.",
                    midFeedback: "Good, keep adjusting your position.",
                    highFeedback: "Almost there, hold steady...",
                    confirmedFeedback: "Perfect! Get ready to begin.",
                    lowStatus: "Step back so your full body fits in the guide.",
                    midStatus: "Good. Keep your body centered in the frame.",
                    highStatus: "Almost ready. Hold still for auto-start.",
                    progressPrompt: "Position yourself within the frame.",
                    confirmedPrompt: "Perfect alignment.",
                    tips: [
                        AlignmentTip(icon: "figure.stand", text: "Full body visible", highlightThreshold: 45),
                        AlignmentTip(icon: "viewfinder", text: "Stay centered", highlightThreshold: 25),
                        AlignmentTip(icon: "figure.walk.motion", text: "Step back if too close", highlightThreshold: 10)
                    ]
                ),
                engine: ExerciseEngineConfig(
                    movementKind: .shoulderRaise,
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
                        startTolerance: 8,
                        completionStyle: .atPeak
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
                    ),
                    qualityRules: ExerciseQualityRules(
                        asymmetryTolerance: 14,
                        torsoLeanTolerance: 28,
                        baseInstabilityTolerance: 0.05,
                        kneeStraightMinimumAngle: 155,
                        supportLimbLiftTolerance: 16,
                        pelvisDriftTolerance: 0.08,
                        sideSelectionActivationAngle: 16
                    )
                )
            )

        case .sitToStand:
            return ExerciseProfile(
                name: "Sit-to-Stand",
                lowHint: "Lean slightly forward and prepare to stand.",
                highHint: "Nice stand. Stay tall, then sit back with control.",
                sessionSteps: [
                    ExerciseStepDefinition(
                        id: 1,
                        instruction: "Sit tall with your feet planted and your weight evenly balanced.",
                        focusArea: "Start Seated",
                        duration: "Hold for 2 seconds"
                    ),
                    ExerciseStepDefinition(
                        id: 2,
                        instruction: "Lean forward and press through both feet to stand up.",
                        focusArea: "Stand Up",
                        duration: "2-3 seconds"
                    ),
                    ExerciseStepDefinition(
                        id: 3,
                        instruction: "Pause in standing with your chest lifted.",
                        focusArea: "Tall Stand",
                        duration: "1 second"
                    ),
                    ExerciseStepDefinition(
                        id: 4,
                        instruction: "Lower back to sitting with control.",
                        focusArea: "Return Down",
                        duration: "2-3 seconds"
                    )
                ],
                referencePoseStyle: .sitToStand,
                alignment: ExerciseAlignmentConfig(
                    joints: [.neck, .root, .leftShoulder, .rightShoulder, .leftHip, .rightHip, .leftKnee, .rightKnee],
                    guideStyle: .standing,
                    initialFeedback: "Sit where your full body stays visible in the frame.",
                    midFeedback: "Good. Keep your chair and feet fully visible.",
                    highFeedback: "Almost ready. Stay centered and steady.",
                    confirmedFeedback: "Great position. Get ready to begin.",
                    lowStatus: "Step back so your chair, hips, and knees fit in the guide.",
                    midStatus: "Good. Keep your whole body and chair centered.",
                    highStatus: "Almost ready. Hold still for auto-start.",
                    progressPrompt: "Show your chair, hips, and knees clearly.",
                    confirmedPrompt: "Perfect alignment.",
                    tips: [
                        AlignmentTip(icon: "chair", text: "Chair visible", highlightThreshold: 35),
                        AlignmentTip(icon: "figure.stand", text: "Feet on the floor", highlightThreshold: 50),
                        AlignmentTip(icon: "viewfinder", text: "Stay centered", highlightThreshold: 20)
                    ]
                ),
                engine: ExerciseEngineConfig(
                    movementKind: .sitToStand,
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
                        startTolerance: 8,
                        completionStyle: .atPeak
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
                    ),
                    qualityRules: ExerciseQualityRules(
                        asymmetryTolerance: 14,
                        torsoLeanTolerance: 30,
                        baseInstabilityTolerance: 0.06,
                        kneeStraightMinimumAngle: 150,
                        supportLimbLiftTolerance: 16,
                        pelvisDriftTolerance: 0.10,
                        sideSelectionActivationAngle: 16
                    )
                )
            )

        case .heelRaise:
            return ExerciseProfile(
                name: "Heel Raise",
                lowHint: "Rise up through your toes in a smooth lift.",
                highHint: "Good height. Hold the lift for a moment.",
                sessionSteps: [
                    ExerciseStepDefinition(
                        id: 1,
                        instruction: "Stand tall with your feet hip-width apart.",
                        focusArea: "Starting Position",
                        duration: "Hold for 2 seconds"
                    ),
                    ExerciseStepDefinition(
                        id: 2,
                        instruction: "Lift your heels and rise smoothly onto your toes.",
                        focusArea: "Lift Up",
                        duration: "2 seconds"
                    ),
                    ExerciseStepDefinition(
                        id: 3,
                        instruction: "Pause at the top with steady balance.",
                        focusArea: "Top Hold",
                        duration: "1 second"
                    ),
                    ExerciseStepDefinition(
                        id: 4,
                        instruction: "Lower your heels back down with control.",
                        focusArea: "Lower Down",
                        duration: "2 seconds"
                    )
                ],
                referencePoseStyle: .heelRaise,
                alignment: ExerciseAlignmentConfig(
                    joints: [.neck, .root, .leftShoulder, .rightShoulder, .leftHip, .rightHip, .leftAnkle, .rightAnkle],
                    guideStyle: .standing,
                    initialFeedback: "Step into view so your full body and both feet are visible.",
                    midFeedback: "Good. Keep both ankles visible in the frame.",
                    highFeedback: "Almost there. Hold steady and stay centered.",
                    confirmedFeedback: "Perfect! Get ready to begin.",
                    lowStatus: "Step back so your full body and feet fit in the guide.",
                    midStatus: "Good. Keep your body centered and your feet visible.",
                    highStatus: "Almost ready. Hold still for auto-start.",
                    progressPrompt: "Show your full body and both feet.",
                    confirmedPrompt: "Perfect alignment.",
                    tips: [
                        AlignmentTip(icon: "figure.stand", text: "Full body visible", highlightThreshold: 45),
                        AlignmentTip(icon: "shoeprints.fill", text: "Both feet visible", highlightThreshold: 30),
                        AlignmentTip(icon: "viewfinder", text: "Stay centered", highlightThreshold: 20)
                    ]
                ),
                engine: ExerciseEngineConfig(
                    movementKind: .heelRaise,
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
                        startTolerance: 8,
                        completionStyle: .atPeak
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
                    ),
                    qualityRules: ExerciseQualityRules(
                        asymmetryTolerance: 14,
                        torsoLeanTolerance: 26,
                        baseInstabilityTolerance: 0.05,
                        kneeStraightMinimumAngle: 150,
                        supportLimbLiftTolerance: 14,
                        pelvisDriftTolerance: 0.08,
                        sideSelectionActivationAngle: 16
                    )
                )
            )

        case .deepSquat:
            return ExerciseProfile(
                name: "Deep Squat",
                lowHint: "Lower a bit more to reach your target depth.",
                highHint: "Hold steady at the bottom, then drive back up.",
                sessionSteps: [
                    ExerciseStepDefinition(
                        id: 1,
                        instruction: "Stand tall with your feet about shoulder-width apart.",
                        focusArea: "Start Tall",
                        duration: "Hold for 2 seconds"
                    ),
                    ExerciseStepDefinition(
                        id: 2,
                        instruction: "Bend your hips and knees to lower into the squat.",
                        focusArea: "Descent",
                        duration: "2-3 seconds"
                    ),
                    ExerciseStepDefinition(
                        id: 3,
                        instruction: "Pause briefly at the bottom with your chest lifted.",
                        focusArea: "Bottom Hold",
                        duration: "1 second"
                    ),
                    ExerciseStepDefinition(
                        id: 4,
                        instruction: "Drive through both feet and return to standing.",
                        focusArea: "Ascent",
                        duration: "2-3 seconds"
                    )
                ],
                referencePoseStyle: .deepSquat,
                alignment: ExerciseAlignmentConfig(
                    joints: [
                        .neck, .root,
                        .leftShoulder, .rightShoulder,
                        .leftHip, .rightHip,
                        .leftKnee, .rightKnee,
                        .leftAnkle, .rightAnkle
                    ],
                    guideStyle: .squat,
                    initialFeedback: "Step back so your shoulders, hips, knees, and ankles all fit in the frame.",
                    midFeedback: "Good. Keep both knees and feet clearly visible.",
                    highFeedback: "Almost there. Stay tall and centered for the squat.",
                    confirmedFeedback: "Great setup. You're ready to squat.",
                    lowStatus: "Step back so your full body and both feet fit in the guide.",
                    midStatus: "Good. Keep your knees and ankles visible and centered.",
                    highStatus: "Almost ready. Hold still for auto-start.",
                    progressPrompt: "Show your full body, knees, and both feet.",
                    confirmedPrompt: "Perfect alignment.",
                    tips: [
                        AlignmentTip(icon: "figure.strengthtraining.traditional", text: "Full body visible", highlightThreshold: 45),
                        AlignmentTip(icon: "shoeprints.fill", text: "Feet and knees visible", highlightThreshold: 30),
                        AlignmentTip(icon: "viewfinder", text: "Stay centered", highlightThreshold: 18)
                    ]
                ),
                engine: ExerciseEngineConfig(
                    movementKind: .deepSquat,
                    requiredJoints: DeepSquatConfig.standard.requiredJoints,
                    angleJoints: (.rightHip, .rightKnee, .rightAnkle),
                    angleTargets: AngleTargets(
                        upThreshold: DeepSquatConfig.standard.thresholds(for: .standard).deepEnoughKneeFlexion,
                        downThreshold: DeepSquatConfig.standard.completionMaxKneeFlexion,
                        targetBand: DeepSquatConfig.standard.thresholds(for: .standard).deepEnoughKneeFlexion...DeepSquatConfig.standard.excellentDepthKneeFlexion,
                        holdBand: DeepSquatConfig.standard.thresholds(for: .standard).deepEnoughKneeFlexion...125
                    ),
                    repRules: RepRules(
                        requiredHoldSeconds: 0.15,
                        minimumTravelDegrees: 75,
                        startTolerance: 0,
                        completionStyle: .returnToStart
                    ),
                    tempo: TempoThresholds(
                        minDuration: DeepSquatConfig.standard.minRepDuration,
                        maxDuration: DeepSquatConfig.standard.maxRepDuration
                    ),
                    warningRules: WarningRules(
                        lowRangeMargin: 10,
                        highRangeMargin: 12,
                        holdDriftTolerance: 14,
                        minTrackingConfidence: DeepSquatConfig.standard.minimumJointConfidence,
                        minOverlayConfidence: 0.18
                    ),
                    riskRules: RiskRules(
                        lowScoreTrigger: 55,
                        lowScoreStreakTrigger: 2,
                        warningBurstTrigger: 3,
                        painPromptCooldown: 90
                    ),
                    qualityRules: ExerciseQualityRules(
                        asymmetryTolerance: 16,
                        torsoLeanTolerance: 30,
                        baseInstabilityTolerance: 0.055,
                        kneeStraightMinimumAngle: 150,
                        supportLimbLiftTolerance: 16,
                        pelvisDriftTolerance: 0.12,
                        sideSelectionActivationAngle: 18
                    )
                )
            )

        case .activeStraightLegRaise:
            return ExerciseProfile(
                name: "Active Straight Leg Raise",
                lowHint: "Lift higher while keeping your knee straight.",
                highHint: "Hold the position, then lower with control.",
                sessionSteps: [
                    ExerciseStepDefinition(
                        id: 1,
                        instruction: "Lie on your back with both legs long and relaxed.",
                        focusArea: "Start Position",
                        duration: "Hold for 2 seconds"
                    ),
                    ExerciseStepDefinition(
                        id: 2,
                        instruction: "Lift one leg upward while keeping the other leg still.",
                        focusArea: "Raise Leg",
                        duration: "2 seconds"
                    ),
                    ExerciseStepDefinition(
                        id: 3,
                        instruction: "Pause at the top with your knee straight.",
                        focusArea: "Top Hold",
                        duration: "1 second"
                    ),
                    ExerciseStepDefinition(
                        id: 4,
                        instruction: "Lower the leg back down slowly and smoothly.",
                        focusArea: "Controlled Lower",
                        duration: "2 seconds"
                    )
                ],
                referencePoseStyle: .activeStraightLegRaise,
                alignment: ExerciseAlignmentConfig(
                    joints: [
                        .neck, .root,
                        .leftHip, .rightHip,
                        .leftKnee, .rightKnee,
                        .leftAnkle, .rightAnkle
                    ],
                    guideStyle: .supine,
                    initialFeedback: "Lie back so your hips, knees, and both ankles are visible in the frame.",
                    midFeedback: "Good. Keep both legs long and fully in view.",
                    highFeedback: "Almost there. Stay still with both legs visible.",
                    confirmedFeedback: "Great setup. Get ready to lift your leg.",
                    lowStatus: "Adjust the device so both legs and your hips stay inside the guide.",
                    midStatus: "Good. Keep both legs centered and fully visible.",
                    highStatus: "Almost ready. Hold still for auto-start.",
                    progressPrompt: "Show your hips and both legs clearly.",
                    confirmedPrompt: "Perfect alignment.",
                    tips: [
                        AlignmentTip(icon: "bed.double.fill", text: "Lie flat and relaxed", highlightThreshold: 18),
                        AlignmentTip(icon: "figure.walk.motion", text: "Both legs fully visible", highlightThreshold: 35),
                        AlignmentTip(icon: "viewfinder", text: "Keep hips centered", highlightThreshold: 22)
                    ]
                ),
                engine: ExerciseEngineConfig(
                    movementKind: .activeStraightLegRaise,
                    requiredJoints: [
                        .neck, .root,
                        .leftShoulder, .rightShoulder,
                        .leftHip, .rightHip,
                        .leftKnee, .rightKnee,
                        .leftAnkle, .rightAnkle
                    ],
                    angleJoints: (.rightHip, .rightKnee, .rightAnkle),
                    angleTargets: AngleTargets(
                        upThreshold: 52,
                        downThreshold: 10,
                        targetBand: 58...82,
                        holdBand: 48...86
                    ),
                    repRules: RepRules(
                        requiredHoldSeconds: 1.0,
                        minimumTravelDegrees: 34,
                        startTolerance: 10,
                        completionStyle: .returnToStart
                    ),
                    tempo: TempoThresholds(
                        minDuration: 1.8,
                        maxDuration: 5.6
                    ),
                    warningRules: WarningRules(
                        lowRangeMargin: 10,
                        highRangeMargin: 14,
                        holdDriftTolerance: 12,
                        minTrackingConfidence: 0.26,
                        minOverlayConfidence: 0.18
                    ),
                    riskRules: RiskRules(
                        lowScoreTrigger: 55,
                        lowScoreStreakTrigger: 2,
                        warningBurstTrigger: 3,
                        painPromptCooldown: 90
                    ),
                    qualityRules: ExerciseQualityRules(
                        asymmetryTolerance: 18,
                        torsoLeanTolerance: 24,
                        baseInstabilityTolerance: 0.05,
                        kneeStraightMinimumAngle: 160,
                        supportLimbLiftTolerance: 18,
                        pelvisDriftTolerance: 0.09,
                        sideSelectionActivationAngle: 16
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
    var score: Int
    var label: String
    var warnings: [WarningType]
    var progressPercent: Int?
    var activeSide: ExerciseSide?

    var holdCompleted: Bool {
        holdDuration > 0
    }
}

final class RepAnalyzer {
    private var config: ExerciseEngineConfig

    var onRepStarted: (() -> Void)?
    var onRepReset: (() -> Void)?
    var onHoldSatisfied: ((CFTimeInterval) -> Void)?
    var onRepCompleted: ((RepMetrics) -> Void)?

    private(set) var inRep = false
    private var startTime: CFTimeInterval = 0
    private var peakAngle: CGFloat = 0
    private var holdStart: CFTimeInterval?
    private var holdMinAngle: CGFloat = .greatestFiniteMagnitude
    private var holdMaxAngle: CGFloat = 0
    private var peakSatisfied = false
    private var holdSatisfiedEmitted = false

    init(config: ExerciseEngineConfig) {
        self.config = config
    }

    func updateConfig(_ newConfig: ExerciseEngineConfig) {
        config = newConfig
        reset()
    }

    func reset() {
        let shouldNotifyReset = inRep || startTime > 0 || peakAngle > 0 || holdStart != nil
        inRep = false
        startTime = 0
        peakAngle = 0
        holdStart = nil
        holdMinAngle = .greatestFiniteMagnitude
        holdMaxAngle = 0
        peakSatisfied = false
        holdSatisfiedEmitted = false
        if shouldNotifyReset {
            onRepReset?()
        }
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
                peakSatisfied = false
                holdSatisfiedEmitted = false
                onRepStarted?()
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
            peakSatisfied = true
            if !holdSatisfiedEmitted {
                holdSatisfiedEmitted = true
                onHoldSatisfied?(holdDuration)
            }
        }

        if repRules.completionStyle == .atPeak && angle >= targets.upThreshold && enoughTravel && holdSatisfied {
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

        if repRules.completionStyle == .returnToStart,
           peakSatisfied,
           angle <= targets.downThreshold + repRules.startTolerance {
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
            warnings: Array(warnings),
            progressPercent: nil,
            activeSide: nil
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

private struct BodyPresenceEvaluation {
    let isPresent: Bool
    let reason: String
}

private struct ExerciseCalibrationState {
    var squatHipBaselineY: CGFloat?
    var squatShoulderBaselineY: CGFloat?
    var squatAnkleBaselineY: CGFloat?
    var squatTorsoBaselineAngle: CGFloat?
    var squatLeftKneeBaselineAngle: CGFloat?
    var squatRightKneeBaselineAngle: CGFloat?
    var squatBodyHeight: CGFloat?
    var squatLeftAnkleBaselineX: CGFloat?
    var squatLeftAnkleBaselineY: CGFloat?
    var squatRightAnkleBaselineX: CGFloat?
    var squatRightAnkleBaselineY: CGFloat?
    var aslrLeftRestAngle: CGFloat?
    var aslrRightRestAngle: CGFloat?
    var aslrLeftAnkleBaselineY: CGFloat?
    var aslrRightAnkleBaselineY: CGFloat?

    mutating func reset() {
        squatHipBaselineY = nil
        squatShoulderBaselineY = nil
        squatAnkleBaselineY = nil
        squatTorsoBaselineAngle = nil
        squatLeftKneeBaselineAngle = nil
        squatRightKneeBaselineAngle = nil
        squatBodyHeight = nil
        squatLeftAnkleBaselineX = nil
        squatLeftAnkleBaselineY = nil
        squatRightAnkleBaselineX = nil
        squatRightAnkleBaselineY = nil
        aslrLeftRestAngle = nil
        aslrRightRestAngle = nil
        aslrLeftAnkleBaselineY = nil
        aslrRightAnkleBaselineY = nil
    }
}

private struct DeepSquatBaseline {
    let hipCenterY: CGFloat
    let shoulderCenterY: CGFloat
    let ankleCenterY: CGFloat
    let torsoAngle: CGFloat
    let leftKneeInnerAngle: CGFloat
    let rightKneeInnerAngle: CGFloat
    let bodyHeight: CGFloat
    let leftAnkle: CGPoint
    let rightAnkle: CGPoint

    var yAxisPointsDown: Bool {
        ankleCenterY > shoulderCenterY
    }
}

private struct DeepSquatBaseline3D {
    let hipCenter: SIMD3<Float>
    let shoulderCenter: SIMD3<Float>
    let ankleCenter: SIMD3<Float>
    let torsoVector: SIMD3<Float>
    let leftKneeInnerAngle: CGFloat
    let rightKneeInnerAngle: CGFloat
    let bodyHeight: CGFloat
    let leftAnkle: SIMD3<Float>
    let rightAnkle: SIMD3<Float>
}

private struct DeepSquatBaselineAccumulator {
    var frameCount = 0
    var hipY: CGFloat = 0
    var shoulderY: CGFloat = 0
    var ankleY: CGFloat = 0
    var torsoAngle: CGFloat = 0
    var leftKneeInnerAngle: CGFloat = 0
    var rightKneeInnerAngle: CGFloat = 0
    var bodyHeight: CGFloat = 0
    var leftAnkleX: CGFloat = 0
    var leftAnkleY: CGFloat = 0
    var rightAnkleX: CGFloat = 0
    var rightAnkleY: CGFloat = 0

    mutating func add(_ metrics: DeepSquatMetrics) {
        frameCount += 1
        hipY += metrics.hipCenter.y
        shoulderY += metrics.shoulderCenter.y
        ankleY += metrics.ankleCenter.y
        torsoAngle += metrics.torsoLeanDegrees
        leftKneeInnerAngle += metrics.leftKneeInnerAngle
        rightKneeInnerAngle += metrics.rightKneeInnerAngle
        bodyHeight += metrics.bodyHeight
        leftAnkleX += metrics.leftAnkle.x
        leftAnkleY += metrics.leftAnkle.y
        rightAnkleX += metrics.rightAnkle.x
        rightAnkleY += metrics.rightAnkle.y
    }

    func makeBaseline() -> DeepSquatBaseline? {
        guard frameCount > 0 else { return nil }
        let count = CGFloat(frameCount)
        return DeepSquatBaseline(
            hipCenterY: hipY / count,
            shoulderCenterY: shoulderY / count,
            ankleCenterY: ankleY / count,
            torsoAngle: torsoAngle / count,
            leftKneeInnerAngle: leftKneeInnerAngle / count,
            rightKneeInnerAngle: rightKneeInnerAngle / count,
            bodyHeight: max(0.12, bodyHeight / count),
            leftAnkle: CGPoint(x: leftAnkleX / count, y: leftAnkleY / count),
            rightAnkle: CGPoint(x: rightAnkleX / count, y: rightAnkleY / count)
        )
    }
}

private struct DeepSquatBaseline3DAccumulator {
    var frameCount = 0
    var hipCenter = SIMD3<Float>(repeating: 0)
    var shoulderCenter = SIMD3<Float>(repeating: 0)
    var ankleCenter = SIMD3<Float>(repeating: 0)
    var torsoVector = SIMD3<Float>(repeating: 0)
    var leftKneeInnerAngle: CGFloat = 0
    var rightKneeInnerAngle: CGFloat = 0
    var bodyHeight: CGFloat = 0
    var leftAnkle = SIMD3<Float>(repeating: 0)
    var rightAnkle = SIMD3<Float>(repeating: 0)

    mutating func add(_ metrics: DeepSquatMetrics) {
        guard
            let hipCenter3D = metrics.hipCenter3D,
            let shoulderCenter3D = metrics.shoulderCenter3D,
            let ankleCenter3D = metrics.ankleCenter3D,
            let leftAnkle3D = metrics.leftAnkle3D,
            let rightAnkle3D = metrics.rightAnkle3D
        else {
            return
        }

        frameCount += 1
        hipCenter += hipCenter3D
        shoulderCenter += shoulderCenter3D
        ankleCenter += ankleCenter3D
        torsoVector += shoulderCenter3D - hipCenter3D
        leftKneeInnerAngle += metrics.leftKneeInnerAngle
        rightKneeInnerAngle += metrics.rightKneeInnerAngle
        bodyHeight += metrics.bodyHeight
        leftAnkle += leftAnkle3D
        rightAnkle += rightAnkle3D
    }

    func makeBaseline() -> DeepSquatBaseline3D? {
        guard frameCount > 0 else { return nil }
        let count = Float(frameCount)
        let cgCount = CGFloat(frameCount)
        return DeepSquatBaseline3D(
            hipCenter: hipCenter / count,
            shoulderCenter: shoulderCenter / count,
            ankleCenter: ankleCenter / count,
            torsoVector: torsoVector / count,
            leftKneeInnerAngle: leftKneeInnerAngle / cgCount,
            rightKneeInnerAngle: rightKneeInnerAngle / cgCount,
            bodyHeight: max(0.12, bodyHeight / cgCount),
            leftAnkle: leftAnkle / count,
            rightAnkle: rightAnkle / count
        )
    }
}

private struct DeepSquatMetrics {
    let uses3DPath: Bool
    let leftKneeInnerAngle: CGFloat
    let rightKneeInnerAngle: CGFloat
    let leftKneeFlexion: CGFloat
    let rightKneeFlexion: CGFloat
    let averageKneeFlexion: CGFloat
    let hipCenter: CGPoint
    let shoulderCenter: CGPoint
    let ankleCenter: CGPoint
    let leftAnkle: CGPoint
    let rightAnkle: CGPoint
    let torsoLeanDegrees: CGFloat
    let hipDropNorm: CGFloat
    let kneeFlexionDiff: CGFloat
    let ankleXDriftNorm: CGFloat
    let ankleYShiftNorm: CGFloat
    let bodyHeight: CGFloat
    let minConfidence: Float
    let averageConfidence: Float
    let confidenceGatePassed: Bool
    let hipCenter3D: SIMD3<Float>?
    let shoulderCenter3D: SIMD3<Float>?
    let ankleCenter3D: SIMD3<Float>?
    let leftAnkle3D: SIMD3<Float>?
    let rightAnkle3D: SIMD3<Float>?
}

private struct DeepSquatRuntimeState {
    var baseline: DeepSquatBaseline?
    var baselineAccumulator = DeepSquatBaselineAccumulator()
    var baseline3D: DeepSquatBaseline3D?
    var baseline3DAccumulator = DeepSquatBaseline3DAccumulator()
    var lastUsed3DPath = false
    var validFrameStreak = 0
    var startStableFrames = 0
    var downwardFrames = 0
    var upwardFrames = 0
    var bottomStableFrames = 0
    var returnStableFrames = 0
    var symmetryWarningFrames = 0
    var torsoMediumFrames = 0
    var ankleInstabilityFrames = 0
    var phase: MovementPhase = .start
    var startedFromStablePosture = false
    var bottomConfirmed = false
    var ascentEntered = false
    var bottomConfirmedFlexion: CGFloat = 0
    var repStartedAt: CFTimeInterval?
    var bottomConfirmedAt: CFTimeInterval?
    var lastHipCenterY: CGFloat?
    var maxAverageKneeFlexion: CGFloat = 0
    var maxHipDropNorm: CGFloat = 0
    var peakTorsoLeanDegrees: CGFloat = 0
    var symmetryDiffMax: CGFloat = 0
    var invalidFramesDuringRep = 0
    var totalFramesDuringRep = 0
    var currentWarnings: Set<WarningType> = []
    var failedRepStreak = 0
    var shallowRepStreak = 0
    var unstableTransitionFrames = 0
    var activeTrackingLossWarned = false
    var bottomTooLongWarned = false
    var pendingCompletedRep: RepMetrics?
    var pendingCompletedMetrics: [String: Double]?
    var pendingFailedReason: String?
    var pendingFailedMetrics: [String: Double]?

    var isActiveRep: Bool {
        repStartedAt != nil
    }

    mutating func resetForNewSession(keepBaseline: Bool = false) {
        let existingBaseline = baseline
        let existingBaseline3D = baseline3D
        self = DeepSquatRuntimeState()
        if keepBaseline {
            baseline = existingBaseline
            baseline3D = existingBaseline3D
        }
    }

    mutating func resetActiveRep(keepBaseline: Bool = true) {
        let existingBaseline = baseline
        let existingAccumulator = baselineAccumulator
        let existingBaseline3D = baseline3D
        let existing3DAccumulator = baseline3DAccumulator
        let used3DPath = lastUsed3DPath
        let failed = failedRepStreak
        let shallow = shallowRepStreak
        self = DeepSquatRuntimeState()
        if keepBaseline {
            baseline = existingBaseline
            baselineAccumulator = existingAccumulator
            baseline3D = existingBaseline3D
            baseline3DAccumulator = existing3DAccumulator
        }
        lastUsed3DPath = used3DPath
        failedRepStreak = failed
        shallowRepStreak = shallow
    }
}

private struct MovementAnalysisSnapshot {
    let repMetric: CGFloat
    let displayMetric: CGFloat
    let progress: Double
    let hint: String
    let phase: MovementPhase
    let activeSide: ExerciseSide?
    let currentWarnings: Set<WarningType>
    let holdProgress: Double
    let debugReason: String
    let debugDetail: String
}

#if DEBUG
struct DebugMovementSnapshot {
    let metric: CGFloat
    let progress: Double
    let phase: MovementPhase
    let hint: String
    let activeSide: ExerciseSide?
    let warnings: [WarningType]
    let debugDetail: String
}
#endif

private struct RepObservationContext {
    var warnings: Set<WarningType> = []
    var activeSide: ExerciseSide?
    var highestProgress: Double = 0
    var latestHint: String = ""

    mutating func merge(_ analysis: MovementAnalysisSnapshot) {
        warnings.formUnion(analysis.currentWarnings)
        activeSide = analysis.activeSide ?? activeSide
        highestProgress = max(highestProgress, analysis.progress)
        if !analysis.hint.isEmpty {
            latestHint = analysis.hint
        }
    }

    mutating func reset() {
        warnings.removeAll()
        activeSide = nil
        highestProgress = 0
        latestHint = ""
    }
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

enum PalmGestureState: Equatable {
    case idle
    case palmDetected
    case holding(progress: Double)
    case completed
    case cancelled(reason: String)
}

struct PalmPoseSnapshot {
    let wrist: CGPoint
    let thumbTip: CGPoint
    let thumbIP: CGPoint?
    let indexMCP: CGPoint
    let indexPIP: CGPoint?
    let indexTip: CGPoint
    let middleMCP: CGPoint
    let middlePIP: CGPoint?
    let middleTip: CGPoint
    let ringMCP: CGPoint
    let ringPIP: CGPoint?
    let ringTip: CGPoint
    let littleMCP: CGPoint
    let littlePIP: CGPoint?
    let littleTip: CGPoint
    let minConfidence: Float
    let averageConfidence: Float
}

struct OpenPalmEvaluation: Equatable {
    let isOpenPalm: Bool
    let confidence: Float
    let center: CGPoint?
    let cancelReason: String?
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
    @Published var activeExerciseSideLabel: String?
    @Published var holdProgress: Double = 0
    @Published var holdSecondsRemaining: Double = 0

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
    @Published var pauseActionSheetRequest: PauseActionSheetRequest?
    @Published private(set) var palmGestureState: PalmGestureState = .idle
    @Published var pauseGestureProgress: Double = 0
    @Published var isPauseGestureHoldActive = false
    @Published var showPauseGestureConfirmation = false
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
    @Published var mlDebugExerciseLine: String = ""
#endif

    private var sessionStart: Date?
    @Published var sessionTimeString: String = "00:00"
    private var timer: Timer?

    @Published var lastRepScore: Int = 0

    // MARK: - Vision

    private let request = VNDetectHumanBodyPoseRequest()
    private let handRequest = VNDetectHumanHandPoseRequest()
    @available(iOS 17.0, *)
    private lazy var bodyPose3DRequest = VNDetectHumanBodyPose3DRequest()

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
    private var holdPhaseStartTime: CFTimeInterval?
    private var exerciseCalibration = ExerciseCalibrationState()
    private let deepSquatConfig = DeepSquatConfig.standard
    private var deepSquatDifficultyBand: DeepSquatDifficultyBand = .standard
    private var deepSquatState = DeepSquatRuntimeState()
    private let deepSquat3DMinimumObservationConfidence: Float = 0.45
    private let deepSquat3DFailureFramesBeforeFallback = 6
    private let deepSquat3DFallbackCooldownSeconds: CFTimeInterval = 4.0
    private var deepSquat3DFailureStreak = 0
    private var deepSquat3DFallbackUntil: CFTimeInterval = 0
    private var deepSquat3DLowerBodyMissingStreak = 0
    private var deepSquatVisionModeDebug = "2d"
    private var deepSquatVisionRequestDebug = "VNDetectHumanBodyPoseRequest"
    private var deepSquatVisionFallbackReason = "inactive"
    private var deepSquatVisionOrientationDebug = "up"
    private var deepSquatFrameAspectDebug = "-"
    private var deepSquatCaptureMetadataDebug = "iface:unknown rot:0 mirror:n"
    private var deepSquatMissingRequiredJointsDebug = "-"
    private var deepSquatConfidenceSummaryDebug = "-"
    private var deepSquat3DObservationConfidenceDebug: Float = 0
    private var repObservationContext = RepObservationContext()
    private var preferredExerciseSide: ExerciseSide?
    private var detectedExerciseSide: ExerciseSide?

    // Presence gating is stricter than the skeleton overlay. A few visible joints are
    // enough to draw helpful feedback, but exercise logic needs a trustworthy body
    // signal before it can safely count reps or issue form warnings.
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

    // Out-of-frame timers intentionally use a grace/warn/pause ladder. Short tracking
    // drops happen naturally with markerless pose tracking, so the app avoids punishing
    // the user for brief Vision instability.
    private let trackingLossIgnoreSeconds: CFTimeInterval = 1.0
    private let trackingLossPauseSeconds: CFTimeInterval = 3.0
    private var trackingLossStartTime: CFTimeInterval?
    private var didWarnTrackingLoss = false
    private var didAutoPauseTrackingLoss = false

    // Pause gesture tracking
    private let pauseGestureHoldDuration: CFTimeInterval = 1.2
    private let pauseGestureConfidenceThreshold: Float = 0.24
    private let pauseGestureStableMovementThreshold: CGFloat = 0.055
    private let pauseGestureResetDelaySeconds: CFTimeInterval = 0.75
    private var pauseGestureHoldStartTime: CFTimeInterval?
    private var pauseGesturePalmCenters: [(timestamp: CFTimeInterval, center: CGPoint)] = []
    private var pauseGestureProgressBucketLogged = 0
    private var pauseGestureConfirmationWorkItem: DispatchWorkItem?

    // Session log state
    private var hasActiveSessionLog = false
    private var sessionId: String = UUID().uuidString
    private var sessionStartedAt: Date = Date()
    private var warningCountsInternal: [WarningType: Int] = [:]
    private var trackingWarningCountsInternal: [WarningType: Int] = [:]
    private var movementWarningCountsInternal: [WarningType: Int] = [:]
    private var recentTrackingWarningEvents: [TrackingWarningEvent] = []
    private var recentMovementWarningEvents: [MovementWarningEvent] = []
    private var interactionEventsInternal: [SessionInteractionEvent] = []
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

    // ML temporal safety is an optional support signal. Rule-based tracking and
    // movement safety still keep the session usable if the model is unavailable or
    // its schema does not match the runtime contract.
    private let poseWindowBuffer = PoseWindowBuffer(windowSizeFrames: 60, targetFPS: 15, minFramesForInference: 30)
    private lazy var struggleClassifier: StruggleClassifierEngine = {
#if DEBUG
        print("[ML] StruggleClassifier deferred load starting.")
#endif
        return StruggleClassifierEngine()
    }()
    private var hysteresisPolicy = StruggleHysteresisPolicy()
    private let inferenceIntervalSeconds: CFTimeInterval = 0.5
    private var lastInferenceTime: CFTimeInterval = 0
    private var safetyRestTimer: Timer?
    private var latestSafetyPainReport: SafetyPainReport?
    private var currentPauseTrigger: PauseTriggerContext?
#if DEBUG
    private var lastMLLogTime: CFTimeInterval = 0
    private var lastTrackingLogTime: CFTimeInterval = 0
    private var debugSampleBufferCount = 0
    private var debugApproxFrameRate: Double = 0
    private var debugLastSampleTimestamp: CFTimeInterval = 0
    private var debugLastVisionObservationCount = 0
    private var debugLastOverlayJointCount = 0
    private var debugLastTrackingJointCount = 0
    private var debugLastPresenceCandidate = false
    private var debugLastTrackingRejectReason = "startup"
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
        static let runStartupSelfTests = "debugRunStartupSelfTests"
    }
#endif

    // MARK: - Init

    init() {
        handRequest.maximumHandCount = 1
        repAnalyzer = RepAnalyzer(config: Exercise.shoulderRaise.profile.engine)
        setupRepAnalyzer()
        hint = Exercise.shoulderRaise.profile.lowHint
        isMLModelAvailable = false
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
        mlDebugText = "ML loading deferred"
        mlDebugSustainText = "u:0.0s s:0.0s clear:0.0s"
        mlDebugInferenceStatusText = "Model loads on first inference"
        mlDebugRiskLine = "risk:0 track10s:0 move10s:0 cooldown:0s"
        mlDebugGateLine = "gate:false minConf:0.00 stable:0.0s lastMove:-"
        mlDebugTrackingLine = "track initializing avg:0.00 miss:1.00 goodAge:--"
        mlDebugExerciseLine = "phase:start metric:0.0 prog:0% side:- warn:- det:-"
        refreshMLDebugEngineSnapshot(now: CACurrentMediaTime())
        if UserDefaults.standard.bool(forKey: DebugDefaultsKey.runStartupSelfTests) {
            let passed = PoseSafetySelfTests.runOnce()
            print("[PoseSafetySelfTests] Startup diagnostics \(passed ? "passed" : "completed with failures").")
        } else {
            print("[PoseSafetySelfTests] Skipped at startup. Enable \(DebugDefaultsKey.runStartupSelfTests) to run DEBUG diagnostics.")
        }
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

    @discardableResult
    func debugRunPoseSafetySelfTests() -> Bool {
        PoseSafetySelfTests.runOnce()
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

    static func debugAnalyzeMovement(
        exercise: Exercise,
        points: [VNHumanBodyPoseObservation.JointName: CGPoint],
        preferredSide: ExerciseSide? = nil,
        previousMetric: CGFloat = 0,
        sessionActive: Bool = true
    ) -> DebugMovementSnapshot? {
        let vm = PoseViewModel()
        vm.exercise = exercise
        vm.preferredExerciseSide = preferredSide
        vm.detectedExerciseSide = preferredSide
        vm.repAnalyzer.updateConfig(exercise.profile.engine)
        vm.lastAngle = previousMetric
        vm.isSessionActive = sessionActive
        vm.exerciseCalibration.reset()

        if exercise == .deepSquat {
            let baseline = DeepSquatBaseline(
                hipCenterY: 0.50,
                shoulderCenterY: 0.36,
                ankleCenterY: 0.87,
                torsoAngle: 0,
                leftKneeInnerAngle: 170,
                rightKneeInnerAngle: 170,
                bodyHeight: 0.51,
                leftAnkle: CGPoint(x: 0.34, y: 0.87),
                rightAnkle: CGPoint(x: 0.66, y: 0.87)
            )
            vm.deepSquatState.baseline = baseline
            vm.deepSquatState.validFrameStreak = vm.deepSquatConfig.minimumValidFramesBeforeStateChange
            vm.deepSquatState.startStableFrames = vm.deepSquatConfig.startStableFrames
            vm.deepSquatState.startedFromStablePosture = true
            vm.deepSquatState.downwardFrames = vm.deepSquatConfig.descentMovementFrames
            vm.deepSquatState.lastHipCenterY = previousMetric > 0 ? 0.54 : nil
            vm.applyDeepSquatBaselineToCalibration(baseline)
        }
        if exercise == .activeStraightLegRaise {
            vm.exerciseCalibration.aslrLeftRestAngle = 6
            vm.exerciseCalibration.aslrRightRestAngle = 6
            vm.exerciseCalibration.aslrLeftAnkleBaselineY = 0.82
            vm.exerciseCalibration.aslrRightAnkleBaselineY = 0.82
        }

        guard let analysis = vm.analyzeMovement(
            profile: exercise.profile,
            points: points,
            confidences: nil,
            timestamp: CACurrentMediaTime()
        ) else {
            return nil
        }

        return DebugMovementSnapshot(
            metric: analysis.displayMetric,
            progress: analysis.progress,
            phase: analysis.phase,
            hint: analysis.hint,
            activeSide: analysis.activeSide,
            warnings: WarningType.allCases.filter { analysis.currentWarnings.contains($0) },
            debugDetail: analysis.debugDetail
        )
    }

    static func debugEvaluateBodyPresence(
        exercise: Exercise,
        points: [VNHumanBodyPoseObservation.JointName: CGPoint]
    ) -> Bool {
        let vm = PoseViewModel()
        return vm.bodyPresenceEvaluation(from: points, profile: exercise.profile).isPresent
    }
#endif

    private func setupRepAnalyzer() {
        repAnalyzer.onRepStarted = { [weak self] in
            self?.repObservationContext.reset()
        }

        repAnalyzer.onRepReset = { [weak self] in
            self?.repObservationContext.reset()
        }

        repAnalyzer.onHoldSatisfied = { [weak self] holdDuration in
            guard let self else { return }
            self.recordInteractionEvent(
                .holdCompleted,
                message: String(format: "Hold reached %.1fs", holdDuration),
                activeSide: self.repObservationContext.activeSide?.rawValue,
                repNumber: self.reps + 1
            )
        }

        repAnalyzer.onRepCompleted = { [weak self] rep in
            guard let self = self else { return }
            self.handleRepCompleted(rep)
        }
    }

    private func handleRepCompleted(_ rep: RepMetrics, metrics: [String: Double]? = nil) {
        let rep = enrichedRepMetrics(from: rep)
        let nextRepNumber = reps + 1

        DispatchQueue.main.async {
            self.reps = nextRepNumber
            self.lastRepScore = rep.score
            self.hint = rep.label
            self.activeExerciseSideLabel = rep.activeSide?.displayName
        }

        recordInteractionEvent(
            .repCompleted,
            message: rep.label,
            activeSide: rep.activeSide?.rawValue,
            repNumber: nextRepNumber,
            metrics: metrics
        )

        if exercise == .deepSquat {
            evaluateRiskPatterns(using: rep, bypassConfidenceGate: true)
        } else {
            evaluateRiskPatterns(using: rep)
        }
        provideVoiceFeedback(for: rep)
        repObservationContext.reset()
    }

    private func updatePalmGestureState(_ state: PalmGestureState) {
        let applyState = {
            self.palmGestureState = state
        }
        if Thread.isMainThread {
            applyState()
        } else {
            DispatchQueue.main.async(execute: applyState)
        }
    }

    private func updatePauseGestureOverlayState(
        holdActive: Bool,
        progress: Double,
        showConfirmation: Bool
    ) {
        let applyState = {
            self.isPauseGestureHoldActive = holdActive
            self.pauseGestureProgress = progress
            self.showPauseGestureConfirmation = showConfirmation
        }
        if Thread.isMainThread {
            applyState()
        } else {
            DispatchQueue.main.async(execute: applyState)
        }
    }

    private func logGestureProgressIfNeeded(_ progress: Double) {
        let bucket = Int((progress * 4).rounded(.down))
        guard bucket > pauseGestureProgressBucketLogged else { return }
        let boundedBucket = min(bucket, 3)
        guard boundedBucket > pauseGestureProgressBucketLogged else { return }

        for nextBucket in (pauseGestureProgressBucketLogged + 1)...boundedBucket {
            recordInteractionEvent(
                .gesturePauseProgressed,
                source: PauseActionSheetSource.gesture.rawValue,
                gestureProgress: Double(nextBucket) * 0.25
            )
        }
        pauseGestureProgressBucketLogged = boundedBucket
    }

    private func interactionSource(for reason: PauseReason) -> String? {
        switch reason {
        case .manual:
            return PauseActionSheetSource.manual.rawValue
        case .gesture:
            return PauseActionSheetSource.gesture.rawValue
        case .setRest, .outOfFrameAuto, .other:
            return nil
        }
    }

    private func recordInteractionEvent(
        _ type: SessionInteractionEventType,
        source: String? = nil,
        pauseReason: String? = nil,
        message: String? = nil,
        gestureProgress: Double? = nil,
        trackingIssue: String? = nil,
        painReport: DetailedPainReport? = nil,
        difficultyAdjustments: [String]? = nil,
        breakDurationSeconds: Int? = nil,
        activeSide: String? = nil,
        repNumber: Int? = nil,
        metrics: [String: Double]? = nil
    ) {
        let appendEvent = {
            let event = SessionInteractionEvent(
                id: UUID().uuidString,
                sessionId: self.sessionId,
                timestamp: Date(),
                type: type.rawValue,
                source: source,
                pauseReason: pauseReason,
                message: message,
                gestureProgress: gestureProgress,
                trackingIssue: trackingIssue,
                bodyArea: painReport?.bodyArea,
                painScore: painReport?.painScore,
                feelingType: painReport?.feelingType,
                onset: painReport?.onset,
                notes: painReport?.notes,
                difficultyAdjustments: difficultyAdjustments,
                breakDurationSeconds: breakDurationSeconds,
                activeSide: activeSide,
                repNumber: repNumber,
                metrics: metrics
            )
            self.interactionEventsInternal.append(event)
        }

        if Thread.isMainThread {
            appendEvent()
        } else {
            DispatchQueue.main.async(execute: appendEvent)
        }
    }

    private func resetPauseGestureState(logCancellation: Bool = false, reason: String? = nil) {
        let shouldLogCancellation = logCancellation && (
            pauseGestureHoldStartTime != nil ||
            isPauseGestureHoldActive ||
            pauseGestureProgress > 0 ||
            pauseGesturePalmCenters.isEmpty == false ||
            palmGestureState != .idle
        )

        pauseGestureConfirmationWorkItem?.cancel()
        pauseGestureConfirmationWorkItem = nil
        pauseGestureHoldStartTime = nil
        pauseGesturePalmCenters.removeAll()
        pauseGestureProgressBucketLogged = 0

        updatePauseGestureOverlayState(holdActive: false, progress: 0, showConfirmation: false)

        if shouldLogCancellation {
            updatePalmGestureState(.cancelled(reason: reason ?? "Gesture cancelled."))
            recordInteractionEvent(
                .gesturePauseCancelled,
                source: PauseActionSheetSource.gesture.rawValue,
                message: reason
            )
        } else {
            updatePalmGestureState(.idle)
        }
    }

    private func presentPauseActionSheet(source: PauseActionSheetSource) {
        let showSheet = {
            self.pauseActionSheetRequest = PauseActionSheetRequest(source: source)
        }
        if Thread.isMainThread {
            showSheet()
        } else {
            DispatchQueue.main.async(execute: showSheet)
        }
        recordInteractionEvent(.pauseSheetOpened, source: source.rawValue)
    }

    func clearPauseActionSheetRequest() {
        guard Thread.isMainThread else {
            ensureMain { [weak self] in self?.clearPauseActionSheetRequest() }
            return
        }
        pauseActionSheetRequest = nil
    }

    func triggerManualPauseFlow() {
        guard Thread.isMainThread else {
            ensureMain { [weak self] in self?.triggerManualPauseFlow() }
            return
        }

        guard isSessionActive else { return }
        recordInteractionEvent(.manualPauseTapped, source: PauseActionSheetSource.manual.rawValue)
        pauseTracking(reason: .manual, speakMessage: false)
        presentPauseActionSheet(source: .manual)
    }

    func recordPainReportStarted(source: PauseActionSheetSource?) {
        recordInteractionEvent(.painReportStarted, source: source?.rawValue)
    }

    func submitDetailedPainReport(_ report: DetailedPainReport, source: PauseActionSheetSource?) {
        guard Thread.isMainThread else {
            ensureMain { [weak self] in self?.submitDetailedPainReport(report, source: source) }
            return
        }

        let severity: String
        switch report.painScore {
        case 7...10:
            severity = "severe"
        case 4...6:
            severity = "moderate"
        case 1...3:
            severity = "mild"
        default:
            severity = "none"
        }

        let event = TherapistPainEvent(
            id: UUID().uuidString,
            sessionId: sessionId,
            exerciseName: activeProfile.name,
            timestamp: Date(),
            level: severity,
            reason: "Pause action sheet pain report",
            warningSnapshot: warningCountsAsStringKeys(),
            details: report
        )

        painEventsInternal.append(event)
        if report.painScore >= 4 {
            TherapistEventService.shared.sendPainEvent(event)
        }

        recordInteractionEvent(
            .painReportSubmitted,
            source: source?.rawValue,
            painReport: report
        )
    }

    func recordDifficultyHelpOpened(source: PauseActionSheetSource?) {
        recordInteractionEvent(.difficultyHelpOpened, source: source?.rawValue)
    }

    func recordDifficultyChangesApplied(_ adjustments: DifficultyAdjustmentSelection) {
        recordInteractionEvent(
            .difficultyChangesApplied,
            difficultyAdjustments: adjustments.selectedOptionKeys
        )
    }

    func recordBreakStarted(seconds: Int) {
        recordInteractionEvent(.breakStarted, breakDurationSeconds: seconds)
    }

    func recordBreakResumed(seconds: Int) {
        recordInteractionEvent(.breakResumed, breakDurationSeconds: seconds)
    }

    func recordSessionEndedFromSafetyFlow(message: String) {
        recordInteractionEvent(.sessionEndedFromSafetyFlow, message: message)
    }

    private func palmPoseSnapshot(from observation: VNHumanHandPoseObservation) -> PalmPoseSnapshot? {
        guard let recognizedPoints = try? observation.recognizedPoints(.all) else {
            return nil
        }

        let requiredJoints: [VNHumanHandPoseObservation.JointName] = [
            .wrist,
            .thumbTip,
            .indexMCP, .indexTip,
            .middleMCP, .middleTip,
            .ringMCP, .ringTip,
            .littleMCP, .littleTip
        ]

        let resolvedPoints = requiredJoints.compactMap { joint -> (VNHumanHandPoseObservation.JointName, VNRecognizedPoint)? in
            guard let point = recognizedPoints[joint] else { return nil }
            return (joint, point)
        }

        guard resolvedPoints.count == requiredJoints.count else {
            return nil
        }

        let confidences = resolvedPoints.map(\.1.confidence)
        let pointMap = Dictionary(uniqueKeysWithValues: resolvedPoints.map { ($0.0, $0.1.location) })

        guard
            let wrist = pointMap[.wrist],
            let thumbTip = pointMap[.thumbTip],
            let indexMCP = pointMap[.indexMCP],
            let indexTip = pointMap[.indexTip],
            let middleMCP = pointMap[.middleMCP],
            let middleTip = pointMap[.middleTip],
            let ringMCP = pointMap[.ringMCP],
            let ringTip = pointMap[.ringTip],
            let littleMCP = pointMap[.littleMCP],
            let littleTip = pointMap[.littleTip]
        else {
            return nil
        }

        func optionalPoint(_ joint: VNHumanHandPoseObservation.JointName) -> CGPoint? {
            recognizedPoints[joint].map(\.location)
        }

        return PalmPoseSnapshot(
            wrist: wrist,
            thumbTip: thumbTip,
            thumbIP: optionalPoint(.thumbIP),
            indexMCP: indexMCP,
            indexPIP: optionalPoint(.indexPIP),
            indexTip: indexTip,
            middleMCP: middleMCP,
            middlePIP: optionalPoint(.middlePIP),
            middleTip: middleTip,
            ringMCP: ringMCP,
            ringPIP: optionalPoint(.ringPIP),
            ringTip: ringTip,
            littleMCP: littleMCP,
            littlePIP: optionalPoint(.littlePIP),
            littleTip: littleTip,
            minConfidence: confidences.min() ?? 0,
            averageConfidence: confidences.reduce(0, +) / Float(max(confidences.count, 1))
        )
    }

    private static func evaluateOpenPalm(
        snapshot: PalmPoseSnapshot,
        confidenceThreshold: Float
    ) -> OpenPalmEvaluation {
        let confidenceFloor = max(0.12, confidenceThreshold * 0.5)
        guard snapshot.averageConfidence >= confidenceThreshold, snapshot.minConfidence >= confidenceFloor else {
            return OpenPalmEvaluation(
                isOpenPalm: false,
                confidence: snapshot.averageConfidence,
                center: nil,
                cancelReason: "Hold your hand steady in view."
            )
        }

        func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
            hypot(a.x - b.x, a.y - b.y)
        }

        let palmBaseSegments = [
            distance(snapshot.indexMCP, snapshot.middleMCP),
            distance(snapshot.middleMCP, snapshot.ringMCP),
            distance(snapshot.ringMCP, snapshot.littleMCP)
        ]
        let palmWidth = max((palmBaseSegments.reduce(0, +) / CGFloat(max(palmBaseSegments.count, 1))), 0.045)

        func fingerIsExtended(mcp: CGPoint, pip: CGPoint?, tip: CGPoint) -> Bool {
            let wristToMCP = distance(snapshot.wrist, mcp)
            let wristToTip = distance(snapshot.wrist, tip)
            let fingerReach = wristToTip - wristToMCP
            let fingerLength = distance(mcp, tip)
            let pipSupport = pip.map { distance($0, tip) } ?? (fingerLength * 0.5)

            return fingerReach > palmWidth * 0.75 &&
                fingerLength > palmWidth * 0.85 &&
                pipSupport > palmWidth * 0.32
        }

        let fingersOpen = [
            fingerIsExtended(mcp: snapshot.indexMCP, pip: snapshot.indexPIP, tip: snapshot.indexTip),
            fingerIsExtended(mcp: snapshot.middleMCP, pip: snapshot.middlePIP, tip: snapshot.middleTip),
            fingerIsExtended(mcp: snapshot.ringMCP, pip: snapshot.ringPIP, tip: snapshot.ringTip),
            fingerIsExtended(mcp: snapshot.littleMCP, pip: snapshot.littlePIP, tip: snapshot.littleTip)
        ].allSatisfy { $0 }

        let fingerSpread = [
            distance(snapshot.indexTip, snapshot.middleTip),
            distance(snapshot.middleTip, snapshot.ringTip),
            distance(snapshot.ringTip, snapshot.littleTip)
        ].reduce(0, +) / 3.0
        let thumbDistance = max(
            distance(snapshot.thumbTip, snapshot.indexMCP),
            distance(snapshot.thumbTip, snapshot.middleMCP)
        )
        let thumbSupport = snapshot.thumbIP.map { distance(snapshot.thumbTip, $0) } ?? distance(snapshot.thumbTip, snapshot.wrist)

        guard
            fingersOpen,
            fingerSpread > palmWidth * 0.55,
            thumbDistance > palmWidth * 0.95,
            thumbSupport > palmWidth * 0.45
        else {
            return OpenPalmEvaluation(
                isOpenPalm: false,
                confidence: snapshot.averageConfidence,
                center: nil,
                cancelReason: "Open your palm fully."
            )
        }

        let palmCenter = CGPoint(
            x: (snapshot.wrist.x + snapshot.indexMCP.x + snapshot.middleMCP.x + snapshot.ringMCP.x + snapshot.littleMCP.x) / 5.0,
            y: (snapshot.wrist.y + snapshot.indexMCP.y + snapshot.middleMCP.y + snapshot.ringMCP.y + snapshot.littleMCP.y) / 5.0
        )

        return OpenPalmEvaluation(
            isOpenPalm: true,
            confidence: snapshot.averageConfidence,
            center: palmCenter,
            cancelReason: nil
        )
    }

    private func evaluateOpenPalm(from observation: VNHumanHandPoseObservation) -> OpenPalmEvaluation {
        guard let snapshot = palmPoseSnapshot(from: observation) else {
            return OpenPalmEvaluation(isOpenPalm: false, confidence: 0, center: nil, cancelReason: "Hand disappeared.")
        }
        return Self.evaluateOpenPalm(snapshot: snapshot, confidenceThreshold: pauseGestureConfidenceThreshold)
    }

#if DEBUG
    static func debugEvaluateOpenPalm(snapshot: PalmPoseSnapshot, confidenceThreshold: Float = 0.24) -> OpenPalmEvaluation {
        evaluateOpenPalm(snapshot: snapshot, confidenceThreshold: confidenceThreshold)
    }
#endif

    private func processHandObservation(_ observation: VNHumanHandPoseObservation?, timestamp: CFTimeInterval) {
        guard isSessionActive, safetyPauseState == nil else {
            if pauseGestureConfirmationWorkItem != nil || showPauseGestureConfirmation || palmGestureState == .completed {
                return
            }
            resetPauseGestureState()
            return
        }

        guard bodyInFrameInternal else {
            resetPauseGestureState(logCancellation: true, reason: "Keep your full body in frame.")
            return
        }

        guard let observation else {
            resetPauseGestureState(logCancellation: true, reason: "Hand disappeared.")
            return
        }

        processOpenPalmEvaluation(evaluateOpenPalm(from: observation), timestamp: timestamp)
    }

    private func processOpenPalmEvaluation(_ evaluation: OpenPalmEvaluation, timestamp: CFTimeInterval) {
        guard evaluation.isOpenPalm, let palmCenter = evaluation.center else {
            resetPauseGestureState(logCancellation: true, reason: evaluation.cancelReason)
            return
        }

        // A pause gesture must be both open and still for long enough. That keeps an
        // ordinary hand wave from becoming an accidental session pause.
        pauseGesturePalmCenters.append((timestamp, palmCenter))
        pauseGesturePalmCenters = pauseGesturePalmCenters.filter {
            timestamp - $0.timestamp <= pauseGestureHoldDuration
        }

        if let anchor = pauseGesturePalmCenters.first?.center {
            let maxDistance = pauseGesturePalmCenters.map {
                hypot($0.center.x - anchor.x, $0.center.y - anchor.y)
            }.max() ?? 0

            if maxDistance > pauseGestureStableMovementThreshold {
                resetPauseGestureState(logCancellation: true, reason: "Keep your hand still.")
                return
            }
        }

        if pauseGestureHoldStartTime == nil {
            pauseGestureHoldStartTime = timestamp
            updatePalmGestureState(.palmDetected)
            recordInteractionEvent(
                .gesturePauseStarted,
                source: PauseActionSheetSource.gesture.rawValue
            )
        }

        let elapsed = max(0, timestamp - (pauseGestureHoldStartTime ?? timestamp))
        let progress = min(1, elapsed / pauseGestureHoldDuration)
        logGestureProgressIfNeeded(progress)

        updatePauseGestureOverlayState(holdActive: true, progress: progress, showConfirmation: false)
        updatePalmGestureState(progress > 0.01 ? .holding(progress: progress) : .palmDetected)

        guard elapsed >= pauseGestureHoldDuration else { return }

        pauseGestureConfirmationWorkItem?.cancel()
        pauseGestureHoldStartTime = nil
        pauseGesturePalmCenters.removeAll()
        pauseGestureProgressBucketLogged = 0
        updatePalmGestureState(.completed)
        recordInteractionEvent(
            .gesturePauseConfirmed,
            source: PauseActionSheetSource.gesture.rawValue
        )

        pauseTracking(reason: .gesture, speakMessage: false)
        updatePalmGestureState(.completed)

        updatePauseGestureOverlayState(holdActive: false, progress: 1, showConfirmation: true)
        DispatchQueue.main.async {
            self.hint = "Session paused."
        }
        presentPauseActionSheet(source: .gesture)

        let workItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.pauseGestureConfirmationWorkItem = nil
            self.updatePauseGestureOverlayState(holdActive: false, progress: 0, showConfirmation: false)
            self.updatePalmGestureState(.idle)
        }
        pauseGestureConfirmationWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + pauseGestureResetDelaySeconds, execute: workItem)
    }

#if DEBUG
    func debugConfigurePalmPauseTestSession(isSessionActive: Bool = true, bodyInFrame: Bool = true) {
        self.isSessionActive = isSessionActive
        self.bodyInFrameInternal = bodyInFrame
        self.safetyPauseState = nil
        self.pauseActionSheetRequest = nil
        self.interactionEventsInternal.removeAll()
        self.resetPauseGestureState()
    }

    func debugConsumePalmEvaluation(_ evaluation: OpenPalmEvaluation, timestamp: CFTimeInterval) {
        processOpenPalmEvaluation(evaluation, timestamp: timestamp)
    }

    var debugInteractionEventTypes: [SessionInteractionEventType] {
        interactionEventsInternal.compactMap { SessionInteractionEventType(rawValue: $0.type) }
    }
#endif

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
        resetPauseGestureState()
        pauseActionSheetRequest = nil
        exerciseCalibration.reset()
        deepSquatState.resetForNewSession()
        repObservationContext.reset()
        detectedExerciseSide = preferredExerciseSide
        activeExerciseSideLabel = preferredExerciseSide?.displayName
        holdPhaseStartTime = nil
        holdProgress = 0
        holdSecondsRemaining = activeProfile.engine.repRules.requiredHoldSeconds

        repAnalyzer.reset()
        repResumeGate.reset()
        sessionStart = Date()
        startTimer()
        recordInteractionEvent(.exerciseStarted, message: activeProfile.name, activeSide: preferredExerciseSide?.rawValue)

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
        resetPauseGestureState()
        pauseActionSheetRequest = nil
        exerciseCalibration.reset()
        deepSquatState.resetForNewSession()
        repObservationContext.reset()
        detectedExerciseSide = preferredExerciseSide
        activeExerciseSideLabel = preferredExerciseSide?.displayName
        holdPhaseStartTime = nil
        holdProgress = 0
        holdSecondsRemaining = activeProfile.engine.repRules.requiredHoldSeconds
        repAnalyzer.reset()
        repResumeGate.reset()
        currentPauseTrigger = nil

        guard hasActiveSessionLog else { return }

        if completionStatusInternal == .inProgress {
            completionStatusInternal = .abandoned
        }
        publishCompletionStatus()
        recordInteractionEvent(
            .exerciseFinished,
            message: completionStatusInternal.rawValue
        )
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
        deepSquatState.resetActiveRep()
        movementPhase = .start
        resetPauseGestureState()
        repObservationContext.reset()
        holdPhaseStartTime = nil
        holdProgress = 0
        holdSecondsRemaining = activeProfile.engine.repRules.requiredHoldSeconds

        recordPauseTimestamp(Date())
        recordInteractionEvent(
            .sessionPaused,
            source: interactionSource(for: reason),
            pauseReason: reason.rawValue
        )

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
        pauseActionSheetRequest = nil
        startTimer()
        repAnalyzer.reset()
        deepSquatState.resetActiveRep()
        repResumeGate.arm(after: CACurrentMediaTime())
        holdPhaseStartTime = nil
        holdProgress = 0
        holdSecondsRemaining = activeProfile.engine.repRules.requiredHoldSeconds
        recordInteractionEvent(.sessionResumed)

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
        resetPauseGestureState()
        pauseActionSheetRequest = nil
        exerciseCalibration.reset()
        deepSquatState.resetForNewSession()
        repObservationContext.reset()
        detectedExerciseSide = preferredExerciseSide
        activeExerciseSideLabel = preferredExerciseSide?.displayName
        holdPhaseStartTime = nil
        holdProgress = 0
        holdSecondsRemaining = activeProfile.engine.repRules.requiredHoldSeconds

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

    func setExercise(_ ex: Exercise, preferredSide: ExerciseSide? = nil) {
        guard Thread.isMainThread else {
            ensureMain { [weak self] in self?.setExercise(ex, preferredSide: preferredSide) }
            return
        }

        if hasActiveSessionLog && completionStatusInternal == .inProgress {
            completionStatusInternal = .abandoned
            publishCompletionStatus()
            finalizeSessionLog()
        }

        exercise = ex
        preferredExerciseSide = preferredSide
        detectedExerciseSide = preferredSide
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
            warningSnapshot: warningCountsAsStringKeys(),
            details: nil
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
            warningSnapshot: warningCountsAsStringKeys(),
            details: nil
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
        handleSampleBuffer(
            sampleBuffer,
            dims,
            CameraFrameMetadata(rotationAngle: 0, isMirrored: false, interfaceOrientation: nil)
        )
    }

    func handleSampleBuffer(
        _ sampleBuffer: CMSampleBuffer,
        _ dims: CMVideoDimensions,
        _ metadata: CameraFrameMetadata
    ) {
        // This is the camera -> Vision boundary. The 2D body request stays as the
        // reliable primary path; Deep Squat can opportunistically use 3D observations
        // but falls back rather than letting weak lower-body tracking poison the session.
        let timestamp = CACurrentMediaTime()
        DispatchQueue.main.async {
            self.previewSize = CGSize(width: Int(dims.width), height: Int(dims.height))
        }
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        let imageOrientation: CGImagePropertyOrientation = .up
        let handler2D = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: imageOrientation)
#if DEBUG
        debugSampleBufferCount += 1
        if debugLastSampleTimestamp > 0 {
            let delta = max(0.0001, timestamp - debugLastSampleTimestamp)
            let instantFPS = 1 / delta
            debugApproxFrameRate = debugApproxFrameRate == 0
                ? instantFPS
                : ((debugApproxFrameRate * 0.82) + (instantFPS * 0.18))
        }
        debugLastSampleTimestamp = timestamp
#endif
        do {
            let shouldRunDeepSquat3D: Bool
            if #available(iOS 17.0, *), activeProfile.engine.movementKind == .deepSquat {
                shouldRunDeepSquat3D = shouldAttemptDeepSquat3D(
                    frameDimensions: dims,
                    timestamp: timestamp,
                    metadata: metadata
                )
            } else {
                shouldRunDeepSquat3D = false
            }
            try handler2D.perform([request, handRequest])
            let deepSquat3DObservation: VNHumanBodyPose3DObservation?
            if shouldRunDeepSquat3D {
                if #available(iOS 17.0, *) {
                    let orientation3D = deepSquat3DImageOrientation(from: metadata)
                    let didPerform3DRequest: Bool
                    do {
                        let handler3D = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: orientation3D)
                        try handler3D.perform([bodyPose3DRequest])
                        didPerform3DRequest = true
                    } catch {
                        noteDeepSquatVisionState(
                            mode: "2d",
                            request: "VNDetectHumanBodyPoseRequest",
                            orientation: "up",
                            frameAspect: deepSquatFrameAspectLabel(frameDimensions: dims, metadata: metadata),
                            captureMetadata: captureMetadataDebugString(metadata),
                            fallbackReason: "3d_request_error",
                            observationConfidence: 0,
                            missingJoints: [],
                            confidenceSummary: error.localizedDescription
                        )
                        noteDeepSquat3DFailure(reason: "3d_request_error", timestamp: timestamp)
                        didPerform3DRequest = false
                    }
                    let observation = didPerform3DRequest ? bodyPose3DRequest.results?.first : nil
                    let observationConfidence = observation?.confidence ?? 0
                    let missingJointNames: [String]
                    if let observation {
                        missingJointNames = deepSquat3DMissingJointNames(in: observation)
                    } else {
                        missingJointNames = [
                            "leftHip", "rightHip", "leftKnee", "rightKnee",
                            "leftAnkle", "rightAnkle", "leftShoulder", "rightShoulder"
                        ]
                    }
                    let frameAspect = deepSquatFrameAspectLabel(frameDimensions: dims, metadata: metadata)
                    let lowerBodyMissingCount = missingJointNames.filter {
                        $0 == "leftHip" || $0 == "rightHip" ||
                        $0 == "leftKnee" || $0 == "rightKnee" ||
                        $0 == "leftAnkle" || $0 == "rightAnkle"
                    }.count

                    if let observation,
                       observationConfidence >= deepSquat3DMinimumObservationConfidence,
                       lowerBodyMissingCount < 4 {
                        deepSquat3DFailureStreak = 0
                        deepSquat3DLowerBodyMissingStreak = 0
                        noteDeepSquatVisionState(
                            mode: "3d",
                            request: "VNDetectHumanBodyPose3DRequest",
                            orientation: deepSquat3DImageOrientationLabel(from: metadata),
                            frameAspect: frameAspect,
                            captureMetadata: captureMetadataDebugString(metadata),
                            fallbackReason: "active_3d",
                            observationConfidence: observationConfidence,
                            missingJoints: missingJointNames,
                            confidenceSummary: "obs3d:\(String(format: "%.2f", observationConfidence)) lowerMiss:\(lowerBodyMissingCount)"
                        )
                        deepSquat3DObservation = observation
                    } else {
                        let fallbackReason: String
                        if observation == nil {
                            fallbackReason = "3d_no_observation"
                        } else if observationConfidence < deepSquat3DMinimumObservationConfidence {
                            fallbackReason = "3d_low_confidence"
                        } else if lowerBodyMissingCount >= 4 {
                            deepSquat3DLowerBodyMissingStreak += 1
                            fallbackReason = "3d_lower_body_missing_\(deepSquat3DLowerBodyMissingStreak)"
                        } else {
                            fallbackReason = "3d_missing_joints"
                        }
                        noteDeepSquatVisionState(
                            mode: "2d",
                            request: "VNDetectHumanBodyPoseRequest",
                            orientation: "up",
                            frameAspect: frameAspect,
                            captureMetadata: captureMetadataDebugString(metadata),
                            fallbackReason: fallbackReason,
                            observationConfidence: observationConfidence,
                            missingJoints: missingJointNames,
                            confidenceSummary: "obs3d:\(String(format: "%.2f", observationConfidence)) lowerMiss:\(lowerBodyMissingCount)"
                        )
                        noteDeepSquat3DFailure(reason: fallbackReason, timestamp: timestamp)
                        deepSquat3DObservation = nil
                    }
                } else {
                    deepSquat3DObservation = nil
                }
            } else {
                deepSquat3DLowerBodyMissingStreak = 0
                deepSquat3DObservation = nil
            }
            processHandObservation(handRequest.results?.first as? VNHumanHandPoseObservation, timestamp: timestamp)
            guard let obs = request.results?.first as? VNHumanBodyPoseObservation else {
#if DEBUG
                debugLastVisionObservationCount = 0
                debugLastTrackingRejectReason = "vision:no_body"
                logTrackingDiagnosticsIfNeeded(timestamp: timestamp)
#endif
                handleNoObservation()
                return
            }
#if DEBUG
            debugLastVisionObservationCount = 1
#endif
            process(observation: obs, deepSquat3DObservation: deepSquat3DObservation)
        } catch {
            processHandObservation(nil, timestamp: timestamp)
#if DEBUG
            debugLastVisionObservationCount = 0
            debugLastTrackingRejectReason = "vision:error"
            logTrackingDiagnosticsIfNeeded(timestamp: timestamp)
#endif
            handleNoObservation()
        }
    }

    // MARK: - Process Vision results

    private func point(
        _ joint: VNHumanBodyPoseObservation.JointName,
        in points: [VNHumanBodyPoseObservation.JointName: CGPoint]
    ) -> CGPoint? {
        points[joint]
    }

    private func angle(
        _ a: VNHumanBodyPoseObservation.JointName,
        _ b: VNHumanBodyPoseObservation.JointName,
        _ c: VNHumanBodyPoseObservation.JointName,
        in points: [VNHumanBodyPoseObservation.JointName: CGPoint]
    ) -> CGFloat? {
        guard let first = point(a, in: points),
              let middle = point(b, in: points),
              let last = point(c, in: points) else {
            return nil
        }

        func px(_ p: CGPoint) -> CGPoint { CGPoint(x: p.x * 1000, y: p.y * 1000) }
        return AngleMath.angleAt(b: px(middle), a: px(first), c: px(last))
    }

    private func midpoint(_ first: CGPoint?, _ second: CGPoint?) -> CGPoint? {
        guard let first, let second else { return nil }
        return CGPoint(x: (first.x + second.x) * 0.5, y: (first.y + second.y) * 0.5)
    }

    private func shoulderReferencePoint(
        in points: [VNHumanBodyPoseObservation.JointName: CGPoint]
    ) -> CGPoint? {
        midpoint(points[.leftShoulder], points[.rightShoulder])
            ?? points[.neck]
            ?? points[.leftShoulder]
            ?? points[.rightShoulder]
    }

    private func trackingConfidenceJoints(for profile: ExerciseProfile) -> [VNHumanBodyPoseObservation.JointName] {
        switch profile.engine.movementKind {
        case .deepSquat:
            return deepSquatConfig.requiredJoints
        case .activeStraightLegRaise:
            return [.root, .leftHip, .rightHip, .leftKnee, .rightKnee, .leftAnkle, .rightAnkle]
        case .shoulderRaise:
            return [.neck, .root, .rightHip, .rightShoulder, .rightElbow]
        case .sitToStand, .heelRaise:
            return [.neck, .root, .rightHip, .rightKnee, .rightAnkle]
        }
    }

    private func minimumPresenceJointCount(for profile: ExerciseProfile) -> Int {
        switch profile.engine.movementKind {
        case .deepSquat:
            return max(6, deepSquatConfig.requiredJoints.count - 2)
        case .activeStraightLegRaise:
            return 5
        case .shoulderRaise:
            return 4
        case .sitToStand, .heelRaise:
            return 4
        }
    }

    private func presenceJoints(for profile: ExerciseProfile) -> [VNHumanBodyPoseObservation.JointName] {
        switch profile.engine.movementKind {
        case .deepSquat:
            return deepSquatConfig.requiredJoints
        case .activeStraightLegRaise:
            return [
                .root,
                .leftHip, .rightHip,
                .leftKnee, .rightKnee,
                .leftAnkle, .rightAnkle,
                .neck
            ]
        case .shoulderRaise:
            return [.neck, .root, .rightHip, .rightShoulder, .rightElbow]
        case .sitToStand, .heelRaise:
            return [.neck, .root, .rightHip, .rightKnee, .rightAnkle]
        }
    }

    private func torsoLength(in points: [VNHumanBodyPoseObservation.JointName: CGPoint]) -> CGFloat {
        let shouldersMid = midpoint(points[.leftShoulder], points[.rightShoulder])
            ?? points[.neck]
        let hipsMid = midpoint(points[.leftHip], points[.rightHip])
            ?? points[.root]

        if let shouldersMid, let hipsMid {
            return max(0.12, hypot(hipsMid.x - shouldersMid.x, hipsMid.y - shouldersMid.y))
        }

        if let neck = points[.neck], let root = points[.root] {
            return max(0.12, hypot(root.x - neck.x, root.y - neck.y))
        }

        return 0.22
    }

    private func torsoLeanDegrees(
        shouldersMid: CGPoint?,
        hipsMid: CGPoint?
    ) -> CGFloat {
        guard let shouldersMid, let hipsMid else { return 0 }
        let dx = shouldersMid.x - hipsMid.x
        let dy = hipsMid.y - shouldersMid.y
        guard abs(dy) > 0.0001 else { return 90 }
        return abs(CGFloat(atan2(Double(dx), Double(dy)) * 180 / .pi))
    }

    private func angle3D(a: SIMD3<Float>, b: SIMD3<Float>, c: SIMD3<Float>) -> CGFloat {
        let first = a - b
        let second = c - b
        let firstLength = simd_length(first)
        let secondLength = simd_length(second)
        guard firstLength > 0.0001, secondLength > 0.0001 else { return 180 }
        let cosine = max(-1, min(1, simd_dot(first / firstLength, second / secondLength)))
        return CGFloat(acos(Double(cosine)) * 180 / .pi)
    }

    private func torsoLeanDegrees3D(hipCenter: SIMD3<Float>, shoulderCenter: SIMD3<Float>) -> CGFloat {
        let torso = shoulderCenter - hipCenter
        let length = simd_length(torso)
        guard length > 0.0001 else { return 0 }
        let vertical = SIMD3<Float>(0, 1, 0)
        let cosine = max(-1, min(1, abs(simd_dot(torso / length, vertical))))
        return CGFloat(acos(Double(cosine)) * 180 / .pi)
    }

    @available(iOS 17.0, *)
    private func deepSquat3DPosition(
        _ joint: VNHumanBodyPose3DObservation.JointName,
        in observation: VNHumanBodyPose3DObservation
    ) -> SIMD3<Float>? {
        guard let point = try? observation.recognizedPoint(joint) else { return nil }
        let transform = point.position
        return SIMD3<Float>(
            transform.columns.3.x,
            transform.columns.3.y,
            transform.columns.3.z
        )
    }

    @available(iOS 17.0, *)
    private func deepSquatCameraRelative3DPosition(
        _ joint: VNHumanBodyPose3DObservation.JointName,
        in observation: VNHumanBodyPose3DObservation
    ) -> SIMD3<Float>? {
        var transform = matrix_identity_float4x4
        if (try? observation.__getCameraRelativePosition(&transform, joint)) != nil {
            return SIMD3<Float>(
                transform.columns.3.x,
                transform.columns.3.y,
                transform.columns.3.z
            )
        }
        return deepSquat3DPosition(joint, in: observation)
    }

    private func poseJointDebugName(_ joint: VNHumanBodyPoseObservation.JointName) -> String {
        switch joint {
        case .leftHip: return "leftHip"
        case .rightHip: return "rightHip"
        case .leftKnee: return "leftKnee"
        case .rightKnee: return "rightKnee"
        case .leftAnkle: return "leftAnkle"
        case .rightAnkle: return "rightAnkle"
        case .leftShoulder: return "leftShoulder"
        case .rightShoulder: return "rightShoulder"
        case .root: return "root"
        case .neck: return "neck"
        default: return String(describing: joint)
        }
    }

    @available(iOS 17.0, *)
    private func poseJointDebugName(_ joint: VNHumanBodyPose3DObservation.JointName) -> String {
        switch joint {
        case .leftHip: return "leftHip"
        case .rightHip: return "rightHip"
        case .leftKnee: return "leftKnee"
        case .rightKnee: return "rightKnee"
        case .leftAnkle: return "leftAnkle"
        case .rightAnkle: return "rightAnkle"
        case .leftShoulder: return "leftShoulder"
        case .rightShoulder: return "rightShoulder"
        default: return String(describing: joint)
        }
    }

    private func isPortraitLiveCameraFrame(_ dims: CMVideoDimensions) -> Bool {
        let width = Int(dims.width)
        let height = Int(dims.height)
        if width == 0 || height == 0 {
            return UIScreen.main.bounds.height >= UIScreen.main.bounds.width
        }
        return height >= width || UIScreen.main.bounds.height >= UIScreen.main.bounds.width
    }

    private func interfaceOrientationLabel(_ orientation: UIInterfaceOrientation?) -> String {
        switch orientation {
        case .portrait: return "portrait"
        case .portraitUpsideDown: return "portraitUpsideDown"
        case .landscapeLeft: return "landscapeLeft"
        case .landscapeRight: return "landscapeRight"
        default: return "unknown"
        }
    }

    private func isPortraitInterfaceOrientation(_ metadata: CameraFrameMetadata) -> Bool {
        switch metadata.interfaceOrientation {
        case .portrait, .portraitUpsideDown:
            return true
        case .landscapeLeft, .landscapeRight:
            return false
        default:
            return UIScreen.main.bounds.height >= UIScreen.main.bounds.width
        }
    }

    private func captureMetadataDebugString(_ metadata: CameraFrameMetadata) -> String {
        String(
            format: "iface:%@ rot:%.0f mirror:%@",
            interfaceOrientationLabel(metadata.interfaceOrientation),
            metadata.rotationAngle,
            metadata.isMirrored ? "y" : "n"
        )
    }

    private func deepSquatFrameAspectLabel(
        frameDimensions: CMVideoDimensions,
        metadata: CameraFrameMetadata
    ) -> String {
        if isPortraitInterfaceOrientation(metadata) {
            return "portrait"
        }
        return isPortraitLiveCameraFrame(frameDimensions) ? "portrait_buffer" : "landscape"
    }

    private func deepSquat3DImageOrientation(from metadata: CameraFrameMetadata) -> CGImagePropertyOrientation {
        switch metadata.interfaceOrientation {
        case .landscapeLeft:
            return .up
        case .landscapeRight:
            return .down
        case .portrait:
            return .right
        case .portraitUpsideDown:
            return .left
        default:
            return .up
        }
    }

    private func deepSquat3DImageOrientationLabel(from metadata: CameraFrameMetadata) -> String {
        switch deepSquat3DImageOrientation(from: metadata) {
        case .up: return "up"
        case .down: return "down"
        case .left: return "left"
        case .right: return "right"
        case .upMirrored: return "upMirrored"
        case .downMirrored: return "downMirrored"
        case .leftMirrored: return "leftMirrored"
        case .rightMirrored: return "rightMirrored"
        @unknown default: return "unknown"
        }
    }

    private func noteDeepSquatVisionState(
        mode: String,
        request: String,
        orientation: String,
        frameAspect: String,
        captureMetadata: String,
        fallbackReason: String,
        observationConfidence: Float,
        missingJoints: [String],
        confidenceSummary: String? = nil
    ) {
        deepSquatVisionModeDebug = mode
        deepSquatVisionRequestDebug = request
        deepSquatVisionOrientationDebug = orientation
        deepSquatFrameAspectDebug = frameAspect
        deepSquatCaptureMetadataDebug = captureMetadata
        deepSquatVisionFallbackReason = fallbackReason
        deepSquat3DObservationConfidenceDebug = observationConfidence
        deepSquatMissingRequiredJointsDebug = missingJoints.isEmpty ? "-" : missingJoints.joined(separator: ",")
        if let confidenceSummary {
            deepSquatConfidenceSummaryDebug = confidenceSummary
        }
    }

    private func resetDeepSquatVisionRuntime() {
        deepSquat3DFailureStreak = 0
        deepSquat3DFallbackUntil = 0
        deepSquat3DLowerBodyMissingStreak = 0
        deepSquatVisionModeDebug = "2d"
        deepSquatVisionRequestDebug = "VNDetectHumanBodyPoseRequest"
        deepSquatVisionFallbackReason = "reset"
        deepSquatVisionOrientationDebug = "up"
        deepSquatFrameAspectDebug = "-"
        deepSquatCaptureMetadataDebug = "iface:unknown rot:0 mirror:n"
        deepSquatMissingRequiredJointsDebug = "-"
        deepSquatConfidenceSummaryDebug = "-"
        deepSquat3DObservationConfidenceDebug = 0
    }

    private func noteDeepSquat3DFailure(reason: String, timestamp: CFTimeInterval) {
        deepSquat3DFailureStreak += 1
        if deepSquat3DFailureStreak >= deepSquat3DFailureFramesBeforeFallback {
            deepSquat3DFallbackUntil = timestamp + deepSquat3DFallbackCooldownSeconds
            print("[DeepSquatVision] 3D fallback activated: \(reason)")
        }
        deepSquatVisionModeDebug = "2d"
        deepSquatVisionRequestDebug = "VNDetectHumanBodyPoseRequest"
        deepSquatVisionFallbackReason = reason
        deepSquatState.lastUsed3DPath = false
    }

    private func shouldAttemptDeepSquat3D(
        frameDimensions: CMVideoDimensions,
        timestamp: CFTimeInterval,
        metadata: CameraFrameMetadata
    ) -> Bool {
        let frameAspect = deepSquatFrameAspectLabel(frameDimensions: frameDimensions, metadata: metadata)
        let requestName = "VNDetectHumanBodyPose3DRequest"
        let captureMetadata = captureMetadataDebugString(metadata)

        if activeProfile.engine.movementKind != .deepSquat {
            noteDeepSquatVisionState(
                mode: "2d",
                request: "VNDetectHumanBodyPoseRequest",
                orientation: "up",
                frameAspect: frameAspect,
                captureMetadata: captureMetadata,
                fallbackReason: "inactive",
                observationConfidence: 0,
                missingJoints: []
            )
            return false
        }

        if isPortraitInterfaceOrientation(metadata) {
            noteDeepSquatVisionState(
                mode: "2d",
                request: "VNDetectHumanBodyPoseRequest",
                orientation: "up",
                frameAspect: frameAspect,
                captureMetadata: captureMetadata,
                fallbackReason: "portrait_interface",
                observationConfidence: 0,
                missingJoints: []
            )
            return false
        }

        if timestamp < deepSquat3DFallbackUntil {
            noteDeepSquatVisionState(
                mode: "2d",
                request: "VNDetectHumanBodyPoseRequest",
                orientation: "up",
                frameAspect: frameAspect,
                captureMetadata: captureMetadata,
                fallbackReason: "3d_cooldown",
                observationConfidence: 0,
                missingJoints: []
            )
            return false
        }

        noteDeepSquatVisionState(
            mode: "3d",
            request: requestName,
            orientation: deepSquat3DImageOrientationLabel(from: metadata),
            frameAspect: frameAspect,
            captureMetadata: captureMetadata,
            fallbackReason: "active_3d",
            observationConfidence: deepSquat3DObservationConfidenceDebug,
            missingJoints: []
        )
        return true
    }

    private func noteDeepSquatRequiredJointDiagnostics(
        recognizedPoints: [VNHumanBodyPoseObservation.JointName: VNRecognizedPoint],
        requiredJoints: [VNHumanBodyPoseObservation.JointName]
    ) {
        guard activeProfile.engine.movementKind == .deepSquat else { return }

        let missing = requiredJoints.compactMap { joint -> String? in
            let confidence = recognizedPoints[joint]?.confidence ?? 0
            return confidence < trackingJointPresentThreshold ? poseJointDebugName(joint) : nil
        }
        let summary = requiredJoints.map { joint in
            let confidence = recognizedPoints[joint]?.confidence ?? 0
            return "\(poseJointDebugName(joint)):\(String(format: "%.2f", confidence))"
        }

        deepSquatMissingRequiredJointsDebug = missing.isEmpty ? "-" : missing.joined(separator: ",")
        deepSquatConfidenceSummaryDebug = summary.joined(separator: " ")
    }

    @available(iOS 17.0, *)
    private func deepSquat3DMissingJointNames(
        in observation: VNHumanBodyPose3DObservation
    ) -> [String] {
        let requiredJoints: [VNHumanBodyPose3DObservation.JointName] = [
            .leftHip, .rightHip,
            .leftKnee, .rightKnee,
            .leftAnkle, .rightAnkle,
            .leftShoulder, .rightShoulder
        ]

        return requiredJoints.compactMap { joint in
            return deepSquatCameraRelative3DPosition(joint, in: observation) == nil
                ? poseJointDebugName(joint)
                : nil
        }
    }

    private func legRaiseDegrees(hip: CGPoint, ankle: CGPoint) -> CGFloat {
        let vertical = abs(hip.y - ankle.y)
        let horizontal = abs(hip.x - ankle.x)
        return CGFloat(atan2(Double(vertical), Double(max(horizontal, 0.0001))) * 180 / .pi)
    }

    private func deepSquatFlexion(
        hip: VNHumanBodyPoseObservation.JointName,
        knee: VNHumanBodyPoseObservation.JointName,
        ankle: VNHumanBodyPoseObservation.JointName,
        points: [VNHumanBodyPoseObservation.JointName: CGPoint]
    ) -> CGFloat? {
        guard let kneeAngle = angle(hip, knee, ankle, in: points) else { return nil }
        return max(0, 180 - kneeAngle)
    }

    private func deepSquatDepthMetrics(
        hipsMid: CGPoint,
        leftAnkle: CGPoint,
        rightAnkle: CGPoint
    ) -> (progress: Double, hipDrop: CGFloat, targetDrop: CGFloat) {
        let baselineHip = exerciseCalibration.squatHipBaselineY ?? hipsMid.y
        let baselineLeftAnkle = exerciseCalibration.squatLeftAnkleBaselineY ?? leftAnkle.y
        let baselineRightAnkle = exerciseCalibration.squatRightAnkleBaselineY ?? rightAnkle.y
        let baselineAnkleAverage = (baselineLeftAnkle + baselineRightAnkle) * 0.5
        let stanceHeight = max(0.14, baselineAnkleAverage - baselineHip)
        let startSlack = max(0.012, stanceHeight * 0.04)
        let targetDrop = max(0.075, stanceHeight * 0.30)
        let hipDrop = max(0, hipsMid.y - baselineHip)
        let adjustedDrop = max(0, hipDrop - startSlack)
        let progress = min(1.25, Double(adjustedDrop / targetDrop))

        return (progress, hipDrop, targetDrop)
    }

    private func updateExerciseCalibration(
        for profile: ExerciseProfile,
        points: [VNHumanBodyPoseObservation.JointName: CGPoint]
    ) {
        switch profile.engine.movementKind {
        case .deepSquat:
            break

        case .activeStraightLegRaise:
            guard
                let leftHip = points[.leftHip],
                let rightHip = points[.rightHip],
                let leftAnkle = points[.leftAnkle],
                let rightAnkle = points[.rightAnkle],
                let leftKneeAngle = angle(.leftHip, .leftKnee, .leftAnkle, in: points),
                let rightKneeAngle = angle(.rightHip, .rightKnee, .rightAnkle, in: points)
            else {
                return
            }

            let leftAngle = legRaiseDegrees(hip: leftHip, ankle: leftAnkle)
            let rightAngle = legRaiseDegrees(hip: rightHip, ankle: rightAnkle)
            guard leftAngle <= 18, rightAngle <= 18, leftKneeAngle >= 150, rightKneeAngle >= 150 else {
                return
            }

            if let baseline = exerciseCalibration.aslrLeftRestAngle {
                exerciseCalibration.aslrLeftRestAngle = (baseline * 0.80) + (leftAngle * 0.20)
            } else {
                exerciseCalibration.aslrLeftRestAngle = leftAngle
            }

            if let baseline = exerciseCalibration.aslrRightRestAngle {
                exerciseCalibration.aslrRightRestAngle = (baseline * 0.80) + (rightAngle * 0.20)
            } else {
                exerciseCalibration.aslrRightRestAngle = rightAngle
            }

            if let baseline = exerciseCalibration.aslrLeftAnkleBaselineY {
                exerciseCalibration.aslrLeftAnkleBaselineY = (baseline * 0.80) + (leftAnkle.y * 0.20)
            } else {
                exerciseCalibration.aslrLeftAnkleBaselineY = leftAnkle.y
            }

            if let baseline = exerciseCalibration.aslrRightAnkleBaselineY {
                exerciseCalibration.aslrRightAnkleBaselineY = (baseline * 0.80) + (rightAnkle.y * 0.20)
            } else {
                exerciseCalibration.aslrRightAnkleBaselineY = rightAnkle.y
            }

        case .shoulderRaise, .sitToStand, .heelRaise:
            break
        }
    }

    private func resolveASLRSide(
        leftRaiseAngle: CGFloat,
        rightRaiseAngle: CGFloat,
        profile: ExerciseProfile
    ) -> ExerciseSide? {
        if let preferredExerciseSide {
            detectedExerciseSide = preferredExerciseSide
            return preferredExerciseSide
        }

        let activation = profile.engine.qualityRules.sideSelectionActivationAngle
        let margin = max(6, profile.engine.qualityRules.asymmetryTolerance * 0.4)

        if max(leftRaiseAngle, rightRaiseAngle) < activation {
            return detectedExerciseSide
        }

        if leftRaiseAngle > rightRaiseAngle + margin {
            detectedExerciseSide = .left
        } else if rightRaiseAngle > leftRaiseAngle + margin {
            detectedExerciseSide = .right
        }

        return detectedExerciseSide
    }

    private func analyzeSimpleAngleExercise(
        profile: ExerciseProfile,
        points: [VNHumanBodyPoseObservation.JointName: CGPoint]
    ) -> MovementAnalysisSnapshot? {
        guard let metric = angle(
            profile.engine.angleJoints.0,
            profile.engine.angleJoints.1,
            profile.engine.angleJoints.2,
            in: points
        ) else {
            return nil
        }

        let phase = nextMovementPhase(
            angle: metric,
            previousAngle: lastAngle,
            targets: profile.engine.angleTargets
        )
        let progress = max(
            0,
            min(1, Double(metric / max(10, profile.engine.angleTargets.targetBand.upperBound)))
        )

        let hint: String
        switch phase {
        case .holding:
            hint = profile.highHint
        case .lowering:
            hint = "Lower with control."
        case .raising:
            hint = profile.lowHint
        case .start:
            hint = profile.lowHint
        }

        return MovementAnalysisSnapshot(
            repMetric: metric,
            displayMetric: metric,
            progress: progress,
            hint: hint,
            phase: phase,
            activeSide: profile.engine.movementKind == .shoulderRaise ? .right : nil,
            currentWarnings: [],
            holdProgress: 0,
            debugReason: phase.rawValue,
            debugDetail: String(
                format: "band:%.0f-%.0f hold:%.1fs",
                profile.engine.angleTargets.targetBand.lowerBound,
                profile.engine.angleTargets.targetBand.upperBound,
                profile.engine.repRules.requiredHoldSeconds
            )
        )
    }

    private func deepSquatConfidenceSummary(
        confidences: [VNHumanBodyPoseObservation.JointName: Float]?
    ) -> (min: Float, average: Float, gatePassed: Bool) {
        guard let confidences else {
            return (1, 1, true)
        }

        let required = deepSquatConfig.requiredJoints
        let values = required.map { confidences[$0] ?? 0 }
        let minConfidence = values.min() ?? 0
        let averageConfidence = values.reduce(0, +) / Float(max(values.count, 1))
        let gatePassed = minConfidence >= deepSquatConfig.minimumJointConfidence &&
            averageConfidence >= deepSquatConfig.minimumAverageConfidence
        return (minConfidence, averageConfidence, gatePassed)
    }

    private func makeDeepSquatMetrics(
        points: [VNHumanBodyPoseObservation.JointName: CGPoint],
        confidences: [VNHumanBodyPoseObservation.JointName: Float]?
    ) -> DeepSquatMetrics? {
        guard
            let leftHip = points[.leftHip],
            let rightHip = points[.rightHip],
            let leftKnee = points[.leftKnee],
            let rightKnee = points[.rightKnee],
            let leftAnkle = points[.leftAnkle],
            let rightAnkle = points[.rightAnkle],
            let leftShoulder = points[.leftShoulder],
            let rightShoulder = points[.rightShoulder]
        else {
            return nil
        }

        let leftKneeInnerAngle = AngleMath.angleAt(
            b: CGPoint(x: leftKnee.x * 1000, y: leftKnee.y * 1000),
            a: CGPoint(x: leftHip.x * 1000, y: leftHip.y * 1000),
            c: CGPoint(x: leftAnkle.x * 1000, y: leftAnkle.y * 1000)
        )
        let rightKneeInnerAngle = AngleMath.angleAt(
            b: CGPoint(x: rightKnee.x * 1000, y: rightKnee.y * 1000),
            a: CGPoint(x: rightHip.x * 1000, y: rightHip.y * 1000),
            c: CGPoint(x: rightAnkle.x * 1000, y: rightAnkle.y * 1000)
        )
        let leftKneeFlexion = max(0, 180 - leftKneeInnerAngle)
        let rightKneeFlexion = max(0, 180 - rightKneeInnerAngle)
        let hipCenter = CGPoint(x: (leftHip.x + rightHip.x) * 0.5, y: (leftHip.y + rightHip.y) * 0.5)
        let shoulderCenter = CGPoint(x: (leftShoulder.x + rightShoulder.x) * 0.5, y: (leftShoulder.y + rightShoulder.y) * 0.5)
        let ankleCenter = CGPoint(x: (leftAnkle.x + rightAnkle.x) * 0.5, y: (leftAnkle.y + rightAnkle.y) * 0.5)
        let fallbackBodyHeight = max(0.12, abs(shoulderCenter.y - ankleCenter.y))
        let baseline = deepSquatState.baseline
        let bodyHeight = max(0.12, baseline?.bodyHeight ?? fallbackBodyHeight)
        let yAxisPointsDown = baseline?.yAxisPointsDown ?? (ankleCenter.y > shoulderCenter.y)
        let baselineHipY = baseline?.hipCenterY ?? hipCenter.y
        let rawHipDrop = yAxisPointsDown ? hipCenter.y - baselineHipY : baselineHipY - hipCenter.y
        let hipDropNorm = max(0, rawHipDrop / max(bodyHeight, 0.0001))
        let ankleXDriftNorm: CGFloat
        let ankleYShiftNorm: CGFloat
        if let baseline {
            ankleXDriftNorm = max(
                abs(leftAnkle.x - baseline.leftAnkle.x),
                abs(rightAnkle.x - baseline.rightAnkle.x)
            ) / max(bodyHeight, 0.0001)
            ankleYShiftNorm = max(
                abs(leftAnkle.y - baseline.leftAnkle.y),
                abs(rightAnkle.y - baseline.rightAnkle.y)
            ) / max(bodyHeight, 0.0001)
        } else {
            ankleXDriftNorm = 0
            ankleYShiftNorm = 0
        }

        let confidence = deepSquatConfidenceSummary(confidences: confidences)

        return DeepSquatMetrics(
            uses3DPath: false,
            leftKneeInnerAngle: leftKneeInnerAngle,
            rightKneeInnerAngle: rightKneeInnerAngle,
            leftKneeFlexion: leftKneeFlexion,
            rightKneeFlexion: rightKneeFlexion,
            averageKneeFlexion: (leftKneeFlexion + rightKneeFlexion) * 0.5,
            hipCenter: hipCenter,
            shoulderCenter: shoulderCenter,
            ankleCenter: ankleCenter,
            leftAnkle: leftAnkle,
            rightAnkle: rightAnkle,
            torsoLeanDegrees: torsoLeanDegrees(shouldersMid: shoulderCenter, hipsMid: hipCenter),
            hipDropNorm: hipDropNorm,
            kneeFlexionDiff: abs(leftKneeFlexion - rightKneeFlexion),
            ankleXDriftNorm: ankleXDriftNorm,
            ankleYShiftNorm: ankleYShiftNorm,
            bodyHeight: bodyHeight,
            minConfidence: confidence.min,
            averageConfidence: confidence.average,
            confidenceGatePassed: confidence.gatePassed,
            hipCenter3D: nil,
            shoulderCenter3D: nil,
            ankleCenter3D: nil,
            leftAnkle3D: nil,
            rightAnkle3D: nil
        )
    }

    @available(iOS 17.0, *)
    private func makeDeepSquatMetrics3D(
        observation: VNHumanBodyPose3DObservation
    ) -> DeepSquatMetrics? {
        guard
            let leftHip = deepSquatCameraRelative3DPosition(.leftHip, in: observation),
            let rightHip = deepSquatCameraRelative3DPosition(.rightHip, in: observation),
            let leftKnee = deepSquatCameraRelative3DPosition(.leftKnee, in: observation),
            let rightKnee = deepSquatCameraRelative3DPosition(.rightKnee, in: observation),
            let leftAnkle = deepSquatCameraRelative3DPosition(.leftAnkle, in: observation),
            let rightAnkle = deepSquatCameraRelative3DPosition(.rightAnkle, in: observation),
            let leftShoulder = deepSquatCameraRelative3DPosition(.leftShoulder, in: observation),
            let rightShoulder = deepSquatCameraRelative3DPosition(.rightShoulder, in: observation)
        else {
            return nil
        }

        let leftKneeInnerAngle = angle3D(a: leftHip, b: leftKnee, c: leftAnkle)
        let rightKneeInnerAngle = angle3D(a: rightHip, b: rightKnee, c: rightAnkle)
        let leftKneeFlexion = max(0, 180 - leftKneeInnerAngle)
        let rightKneeFlexion = max(0, 180 - rightKneeInnerAngle)
        let hipCenter3D = (leftHip + rightHip) * 0.5
        let shoulderCenter3D = (leftShoulder + rightShoulder) * 0.5
        let ankleCenter3D = (leftAnkle + rightAnkle) * 0.5
        let fallbackHeight = max(0.12, CGFloat(observation.bodyHeight > 0 ? observation.bodyHeight : simd_length(shoulderCenter3D - ankleCenter3D)))
        let baseline3D = deepSquatState.baseline3D
        let bodyHeight = max(0.12, baseline3D?.bodyHeight ?? fallbackHeight)
        let baselineHipY = baseline3D?.hipCenter.y ?? hipCenter3D.y
        let rawHipDrop = CGFloat(baselineHipY - hipCenter3D.y)
        let hipDropNorm = max(0, rawHipDrop / max(bodyHeight, 0.0001))

        let ankleXDriftNorm: CGFloat
        let ankleYShiftNorm: CGFloat
        if let baseline3D {
            let leftHorizontal = simd_length(SIMD2<Float>(leftAnkle.x - baseline3D.leftAnkle.x, leftAnkle.z - baseline3D.leftAnkle.z))
            let rightHorizontal = simd_length(SIMD2<Float>(rightAnkle.x - baseline3D.rightAnkle.x, rightAnkle.z - baseline3D.rightAnkle.z))
            ankleXDriftNorm = CGFloat(max(leftHorizontal, rightHorizontal)) / max(bodyHeight, 0.0001)
            ankleYShiftNorm = max(
                abs(CGFloat(leftAnkle.y - baseline3D.leftAnkle.y)),
                abs(CGFloat(rightAnkle.y - baseline3D.rightAnkle.y))
            ) / max(bodyHeight, 0.0001)
        } else {
            ankleXDriftNorm = 0
            ankleYShiftNorm = 0
        }

        let observationConfidence = max(0, min(1, observation.confidence))
        let gatePassed = observationConfidence >= deepSquatConfig.minimumAverageConfidence

        return DeepSquatMetrics(
            uses3DPath: true,
            leftKneeInnerAngle: leftKneeInnerAngle,
            rightKneeInnerAngle: rightKneeInnerAngle,
            leftKneeFlexion: leftKneeFlexion,
            rightKneeFlexion: rightKneeFlexion,
            averageKneeFlexion: (leftKneeFlexion + rightKneeFlexion) * 0.5,
            hipCenter: CGPoint(x: CGFloat(hipCenter3D.x), y: CGFloat(hipCenter3D.y)),
            shoulderCenter: CGPoint(x: CGFloat(shoulderCenter3D.x), y: CGFloat(shoulderCenter3D.y)),
            ankleCenter: CGPoint(x: CGFloat(ankleCenter3D.x), y: CGFloat(ankleCenter3D.y)),
            leftAnkle: CGPoint(x: CGFloat(leftAnkle.x), y: CGFloat(leftAnkle.y)),
            rightAnkle: CGPoint(x: CGFloat(rightAnkle.x), y: CGFloat(rightAnkle.y)),
            torsoLeanDegrees: torsoLeanDegrees3D(hipCenter: hipCenter3D, shoulderCenter: shoulderCenter3D),
            hipDropNorm: hipDropNorm,
            kneeFlexionDiff: abs(leftKneeFlexion - rightKneeFlexion),
            ankleXDriftNorm: ankleXDriftNorm,
            ankleYShiftNorm: ankleYShiftNorm,
            bodyHeight: bodyHeight,
            minConfidence: observationConfidence,
            averageConfidence: observationConfidence,
            confidenceGatePassed: gatePassed,
            hipCenter3D: hipCenter3D,
            shoulderCenter3D: shoulderCenter3D,
            ankleCenter3D: ankleCenter3D,
            leftAnkle3D: leftAnkle,
            rightAnkle3D: rightAnkle
        )
    }

    private func deepSquatStartPosture(_ metrics: DeepSquatMetrics) -> Bool {
        metrics.averageKneeFlexion <= deepSquatConfig.startMaxKneeFlexion &&
            metrics.hipDropNorm <= deepSquatConfig.startMaxHipDropNorm &&
            metrics.torsoLeanDegrees <= deepSquatConfig.startMaxTorsoLeanDegrees &&
            metrics.kneeFlexionDiff <= deepSquatConfig.startMaxKneeFlexionDiff &&
            metrics.confidenceGatePassed
    }

    private func deepSquatBottomBand(_ metrics: DeepSquatMetrics) -> Bool {
        let thresholds = deepSquatConfig.thresholds(for: deepSquatDifficultyBand)
        return metrics.averageKneeFlexion >= thresholds.deepEnoughKneeFlexion &&
            metrics.hipDropNorm >= thresholds.deepEnoughHipDropNorm &&
            metrics.torsoLeanDegrees <= thresholds.torsoLeanLimit &&
            metrics.kneeFlexionDiff <= deepSquatConfig.bottomMaxKneeFlexionDiff &&
            metrics.ankleXDriftNorm <= deepSquatConfig.bottomMaxAnkleXDriftNorm &&
            metrics.confidenceGatePassed
    }

    private func deepSquatExcellentDepth(_ metrics: DeepSquatMetrics) -> Bool {
        metrics.averageKneeFlexion >= deepSquatConfig.excellentDepthKneeFlexion &&
            metrics.hipDropNorm >= deepSquatConfig.excellentDepthHipDropNorm &&
            metrics.torsoLeanDegrees <= deepSquatConfig.excellentDepthTorsoLean
    }

    private func captureDeepSquatBaselineIfNeeded(metrics: DeepSquatMetrics) -> Bool {
        guard deepSquatState.baseline == nil else { return true }
        guard metrics.confidenceGatePassed,
              metrics.averageKneeFlexion <= deepSquatConfig.startMaxKneeFlexion,
              metrics.torsoLeanDegrees <= deepSquatConfig.startMaxTorsoLeanDegrees,
              metrics.kneeFlexionDiff <= deepSquatConfig.startMaxKneeFlexionDiff else {
            return false
        }

        if metrics.uses3DPath {
            deepSquatState.baseline3DAccumulator.add(metrics)
        }
        deepSquatState.baselineAccumulator.add(metrics)
        if deepSquatState.baselineAccumulator.frameCount >= deepSquatConfig.baselineFrameCount,
           let baseline = deepSquatState.baselineAccumulator.makeBaseline() {
            deepSquatState.baseline = baseline
            if metrics.uses3DPath,
               deepSquatState.baseline3DAccumulator.frameCount >= deepSquatConfig.baselineFrameCount {
                deepSquatState.baseline3D = deepSquatState.baseline3DAccumulator.makeBaseline()
            }
            applyDeepSquatBaselineToCalibration(baseline)
        }
        return deepSquatState.baseline != nil
    }

    private func applyDeepSquatBaselineToCalibration(_ baseline: DeepSquatBaseline) {
        exerciseCalibration.squatHipBaselineY = baseline.hipCenterY
        exerciseCalibration.squatShoulderBaselineY = baseline.shoulderCenterY
        exerciseCalibration.squatAnkleBaselineY = baseline.ankleCenterY
        exerciseCalibration.squatTorsoBaselineAngle = baseline.torsoAngle
        exerciseCalibration.squatLeftKneeBaselineAngle = baseline.leftKneeInnerAngle
        exerciseCalibration.squatRightKneeBaselineAngle = baseline.rightKneeInnerAngle
        exerciseCalibration.squatBodyHeight = baseline.bodyHeight
        exerciseCalibration.squatLeftAnkleBaselineX = baseline.leftAnkle.x
        exerciseCalibration.squatLeftAnkleBaselineY = baseline.leftAnkle.y
        exerciseCalibration.squatRightAnkleBaselineX = baseline.rightAnkle.x
        exerciseCalibration.squatRightAnkleBaselineY = baseline.rightAnkle.y
    }

    private func deepSquatMetricsDictionary(
        metrics: DeepSquatMetrics,
        duration: CFTimeInterval? = nil
    ) -> [String: Double] {
        var output: [String: Double] = [
            "leftKneeFlexion": Double(metrics.leftKneeFlexion),
            "rightKneeFlexion": Double(metrics.rightKneeFlexion),
            "avgKneeFlexion": Double(metrics.averageKneeFlexion),
            "hipDropNorm": Double(metrics.hipDropNorm),
            "torsoLeanDegrees": Double(metrics.torsoLeanDegrees),
            "kneeFlexionDiff": Double(metrics.kneeFlexionDiff),
            "ankleXDriftNorm": Double(metrics.ankleXDriftNorm),
            "ankleYShiftNorm": Double(metrics.ankleYShiftNorm),
            "minConfidence": Double(metrics.minConfidence),
            "avgConfidence": Double(metrics.averageConfidence),
            "uses3DPath": metrics.uses3DPath ? 1 : 0
        ]
        if let duration {
            output["repDuration"] = duration
        }
        return output
    }

    private func deepSquatCompletedMetrics(duration: CFTimeInterval) -> [String: Double] {
        [
            "avgBottomKneeFlexion": Double(deepSquatState.bottomConfirmedFlexion),
            "maxHipDropNorm": Double(deepSquatState.maxHipDropNorm),
            "peakTorsoLeanDegrees": Double(deepSquatState.peakTorsoLeanDegrees),
            "symmetryDiffMax": Double(deepSquatState.symmetryDiffMax),
            "repDuration": Double(duration),
            "uses3DPath": deepSquatState.lastUsed3DPath ? 1 : 0
        ]
    }

    private func completeDeepSquatRep(metrics: DeepSquatMetrics, timestamp: CFTimeInterval) {
        let duration = timestamp - (deepSquatState.repStartedAt ?? timestamp)
        let warningArray = Array(deepSquatState.currentWarnings)
        var score = 100
        if deepSquatState.maxHipDropNorm < deepSquatConfig.thresholds(for: deepSquatDifficultyBand).deepEnoughHipDropNorm { score -= 25 }
        if deepSquatState.maxAverageKneeFlexion < deepSquatConfig.thresholds(for: deepSquatDifficultyBand).deepEnoughKneeFlexion { score -= 25 }
        if deepSquatState.peakTorsoLeanDegrees > deepSquatConfig.torsoLeanWarning { score -= 15 }
        if deepSquatState.symmetryDiffMax > deepSquatConfig.bottomMaxKneeFlexionDiff { score -= 10 }
        if duration < deepSquatConfig.minRepDuration { score -= 20 }
        if duration > deepSquatConfig.maxRepDuration { score -= 20 }

        let reachedExcellentDepth = deepSquatState.maxAverageKneeFlexion >= deepSquatConfig.excellentDepthKneeFlexion &&
            deepSquatState.maxHipDropNorm >= deepSquatConfig.excellentDepthHipDropNorm &&
            deepSquatState.peakTorsoLeanDegrees <= deepSquatConfig.excellentDepthTorsoLean
        let label = reachedExcellentDepth
            ? "Excellent depth and control."
            : "Good squat. Keep the movement controlled."
        let completedMetrics = deepSquatCompletedMetrics(duration: duration)
        let rep = RepMetrics(
            duration: duration,
            peakAngle: deepSquatState.maxAverageKneeFlexion,
            holdDuration: deepSquatState.bottomConfirmedAt.map { max(0, timestamp - $0) } ?? 0,
            score: max(0, min(100, score)),
            label: label,
            warnings: warningArray,
            progressPercent: Int(round(min(1, deepSquatState.maxHipDropNorm / max(0.01, deepSquatConfig.thresholds(for: deepSquatDifficultyBand).deepEnoughHipDropNorm)) * 100)),
            activeSide: nil
        )
        deepSquatState.resetActiveRep()
        deepSquatState.failedRepStreak = 0
        deepSquatState.shallowRepStreak = 0
        deepSquatState.pendingCompletedRep = rep
        deepSquatState.pendingCompletedMetrics = completedMetrics
    }

    private func failDeepSquatRep(reason: String, metrics: DeepSquatMetrics, timestamp: CFTimeInterval) {
        let duration = timestamp - (deepSquatState.repStartedAt ?? timestamp)
        let failedMetrics = deepSquatMetricsDictionary(metrics: metrics, duration: duration)
        deepSquatState.failedRepStreak += 1
        if deepSquatState.maxHipDropNorm < deepSquatConfig.noRepMinHipDropNorm ||
            deepSquatState.maxAverageKneeFlexion < deepSquatConfig.thresholds(for: deepSquatDifficultyBand).deepEnoughKneeFlexion {
            deepSquatState.shallowRepStreak += 1
        }
        let failedRepStreak = deepSquatState.failedRepStreak
        let shallowRepStreak = deepSquatState.shallowRepStreak

        if failedRepStreak >= 3 || shallowRepStreak >= 3 {
            evaluateMovementRiskEvents(
                events: [(.lowRange, .medium)],
                now: timestamp,
                bypassConfidenceGate: metrics.confidenceGatePassed
            )
        }

        deepSquatState.resetActiveRep()
        deepSquatState.failedRepStreak = failedRepStreak
        deepSquatState.shallowRepStreak = shallowRepStreak
        deepSquatState.pendingFailedReason = reason
        deepSquatState.pendingFailedMetrics = failedMetrics
    }

    private func updateDeepSquatRiskInputs(metrics: DeepSquatMetrics, timestamp: CFTimeInterval) {
        var events: [(type: WarningType, severity: MovementWarningSeverity)] = []

        if metrics.kneeFlexionDiff > deepSquatConfig.bottomMaxKneeFlexionDiff {
            deepSquatState.symmetryWarningFrames += 1
            if deepSquatState.symmetryWarningFrames == deepSquatConfig.symmetryWarningFrames {
                events.append((.asymmetry, .low))
            }
        } else {
            deepSquatState.symmetryWarningFrames = 0
        }

        if metrics.torsoLeanDegrees > deepSquatConfig.torsoLeanMedium {
            deepSquatState.torsoMediumFrames += 1
            if deepSquatState.torsoMediumFrames == 3 {
                events.append((.trunkCompensation, .medium))
            }
        } else {
            deepSquatState.torsoMediumFrames = 0
        }

        let nearBottom = metrics.averageKneeFlexion >= 70 || metrics.hipDropNorm >= deepSquatConfig.lowerMoreHipDropBand.lowerBound
        if nearBottom && metrics.torsoLeanDegrees > deepSquatConfig.torsoLeanHigh {
            events.append((.trunkCompensation, .high))
        } else if metrics.torsoLeanDegrees > deepSquatConfig.torsoLeanWarning {
            events.append((.trunkCompensation, .low))
        }

        if metrics.ankleXDriftNorm > deepSquatConfig.bottomMaxAnkleXDriftNorm ||
            metrics.ankleYShiftNorm > deepSquatConfig.bottomMaxAnkleYShiftNorm {
            deepSquatState.ankleInstabilityFrames += 1
            if deepSquatState.ankleInstabilityFrames == deepSquatConfig.ankleInstabilityFrames {
                events.append((.unstableBase, .medium))
            }
        } else {
            deepSquatState.ankleInstabilityFrames = 0
        }

        guard !events.isEmpty else { return }
        evaluateMovementRiskEvents(events: events, now: timestamp, bypassConfidenceGate: metrics.confidenceGatePassed)
    }

    private func analyzeDeepSquat(
        profile: ExerciseProfile,
        points: [VNHumanBodyPoseObservation.JointName: CGPoint],
        confidences: [VNHumanBodyPoseObservation.JointName: Float]?,
        timestamp: CFTimeInterval,
        deepSquat3DObservation: VNHumanBodyPose3DObservation? = nil
    ) -> MovementAnalysisSnapshot? {
        let metrics: DeepSquatMetrics?
        if #available(iOS 17.0, *), let deepSquat3DObservation {
            metrics = makeDeepSquatMetrics3D(observation: deepSquat3DObservation)
                ?? makeDeepSquatMetrics(points: points, confidences: confidences)
        } else {
            metrics = makeDeepSquatMetrics(points: points, confidences: confidences)
        }

        guard let metrics else {
            return nil
        }
        deepSquatState.lastUsed3DPath = metrics.uses3DPath

        let thresholds = deepSquatConfig.thresholds(for: deepSquatDifficultyBand)
        let baselineFrameCount = metrics.uses3DPath
            ? max(deepSquatState.baseline3DAccumulator.frameCount, deepSquatState.baselineAccumulator.frameCount)
            : deepSquatState.baselineAccumulator.frameCount
        let baselineReady = captureDeepSquatBaselineIfNeeded(metrics: metrics)
        let baselineProgress = min(
            0.95,
            Double(baselineFrameCount) / Double(max(1, deepSquatConfig.baselineFrameCount))
        )

        guard baselineReady else {
            return MovementAnalysisSnapshot(
                repMetric: 0,
                displayMetric: metrics.averageKneeFlexion,
                progress: baselineProgress,
                hint: metrics.confidenceGatePassed
                    ? "Stand tall while I capture your squat baseline."
                    : "Move fully into frame.",
                phase: .start,
                activeSide: nil,
                currentWarnings: metrics.confidenceGatePassed ? [] : [.outOfFrame],
                holdProgress: 0,
                debugReason: metrics.confidenceGatePassed ? "baseline" : WarningType.outOfFrame.rawValue,
                debugDetail: String(
                    format: "src:%@ baseline:%d/%d minC:%.2f avgC:%.2f",
                    metrics.uses3DPath ? "3d" : "2d",
                    baselineFrameCount,
                    deepSquatConfig.baselineFrameCount,
                    metrics.minConfidence,
                    metrics.averageConfidence
                )
            )
        }

        guard isSessionActive else {
            if deepSquatState.isActiveRep {
                deepSquatState.resetActiveRep()
            }
            deepSquatState.phase = .start
            deepSquatState.validFrameStreak = 0
            deepSquatState.startStableFrames = 0
            deepSquatState.bottomStableFrames = 0
            deepSquatState.returnStableFrames = 0
            deepSquatState.lastHipCenterY = metrics.hipCenter.y
            return MovementAnalysisSnapshot(
                repMetric: metrics.averageKneeFlexion,
                displayMetric: metrics.averageKneeFlexion,
                progress: 0,
                hint: "Stand tall and wait for the session to begin.",
                phase: .start,
                activeSide: nil,
                currentWarnings: metrics.confidenceGatePassed ? [] : [.outOfFrame],
                holdProgress: 0,
                debugReason: "inactive",
                debugDetail: String(
                    format: "src:%@ inactive L:%.0f R:%.0f avg:%.0f drop:%.2f lean:%.0f c:%.2f/%.2f",
                    metrics.uses3DPath ? "3d" : "2d",
                    metrics.leftKneeFlexion,
                    metrics.rightKneeFlexion,
                    metrics.averageKneeFlexion,
                    metrics.hipDropNorm,
                    metrics.torsoLeanDegrees,
                    metrics.minConfidence,
                    metrics.averageConfidence
                )
            )
        }

        if metrics.confidenceGatePassed {
            deepSquatState.validFrameStreak += 1
        } else {
            deepSquatState.validFrameStreak = 0
            if deepSquatState.isActiveRep {
                deepSquatState.invalidFramesDuringRep += 1
                deepSquatState.totalFramesDuringRep += 1
            }
        }

        let stateChangesAllowed = deepSquatState.validFrameStreak >= deepSquatConfig.minimumValidFramesBeforeStateChange
        let yAxisPointsDown = deepSquatState.baseline?.yAxisPointsDown ?? true
        let previousHipY = deepSquatState.lastHipCenterY
        let hipMoveEpsilon: CGFloat = 0.003
        let movingDown = previousHipY.map {
            yAxisPointsDown
                ? metrics.hipCenter.y > $0 + hipMoveEpsilon
                : metrics.hipCenter.y < $0 - hipMoveEpsilon
        } ?? false
        let movingUp = previousHipY.map {
            yAxisPointsDown
                ? metrics.hipCenter.y < $0 - hipMoveEpsilon
                : metrics.hipCenter.y > $0 + hipMoveEpsilon
        } ?? false
        deepSquatState.lastHipCenterY = metrics.hipCenter.y

        if movingDown {
            deepSquatState.downwardFrames += 1
            deepSquatState.upwardFrames = 0
        } else if movingUp {
            deepSquatState.upwardFrames += 1
            deepSquatState.downwardFrames = 0
        }

        let startPosture = deepSquatStartPosture(metrics)
        if startPosture {
            deepSquatState.startStableFrames += 1
        } else {
            deepSquatState.startStableFrames = 0
        }
        let startStable = deepSquatState.startStableFrames >= deepSquatConfig.startStableFrames
        if startStable {
            deepSquatState.startedFromStablePosture = true
        }

        var warnings: Set<WarningType> = []
        if metrics.torsoLeanDegrees > deepSquatConfig.torsoLeanWarning &&
            (metrics.averageKneeFlexion >= 70 || metrics.hipDropNorm >= deepSquatConfig.lowerMoreHipDropBand.lowerBound) {
            warnings.insert(.trunkCompensation)
        }
        if metrics.kneeFlexionDiff > deepSquatConfig.bottomMaxKneeFlexionDiff {
            warnings.insert(.asymmetry)
        }
        if metrics.ankleXDriftNorm > deepSquatConfig.bottomMaxAnkleXDriftNorm ||
            metrics.ankleYShiftNorm > deepSquatConfig.bottomMaxAnkleYShiftNorm {
            warnings.insert(.unstableBase)
        }

        if stateChangesAllowed {
            updateDeepSquatRiskInputs(metrics: metrics, timestamp: timestamp)
        }

        if deepSquatState.isActiveRep {
            deepSquatState.totalFramesDuringRep += 1
            deepSquatState.maxAverageKneeFlexion = max(deepSquatState.maxAverageKneeFlexion, metrics.averageKneeFlexion)
            deepSquatState.maxHipDropNorm = max(deepSquatState.maxHipDropNorm, metrics.hipDropNorm)
            deepSquatState.peakTorsoLeanDegrees = max(deepSquatState.peakTorsoLeanDegrees, metrics.torsoLeanDegrees)
            deepSquatState.symmetryDiffMax = max(deepSquatState.symmetryDiffMax, metrics.kneeFlexionDiff)
            deepSquatState.currentWarnings.formUnion(warnings)
        }

        let descentCriteria = metrics.averageKneeFlexion >= deepSquatConfig.descentMinKneeFlexion &&
            metrics.hipDropNorm >= deepSquatConfig.descentMinHipDropNorm &&
            deepSquatState.downwardFrames >= deepSquatConfig.descentMovementFrames

        if stateChangesAllowed,
           !deepSquatState.isActiveRep,
           startStable || deepSquatState.startedFromStablePosture,
           descentCriteria {
            deepSquatState.phase = .raising
            deepSquatState.repStartedAt = timestamp
            deepSquatState.bottomConfirmed = false
            deepSquatState.ascentEntered = false
            deepSquatState.bottomConfirmedFlexion = 0
            deepSquatState.bottomConfirmedAt = nil
            deepSquatState.maxAverageKneeFlexion = metrics.averageKneeFlexion
            deepSquatState.maxHipDropNorm = metrics.hipDropNorm
            deepSquatState.peakTorsoLeanDegrees = metrics.torsoLeanDegrees
            deepSquatState.symmetryDiffMax = metrics.kneeFlexionDiff
            deepSquatState.invalidFramesDuringRep = 0
            deepSquatState.totalFramesDuringRep = 1
            deepSquatState.currentWarnings = warnings
            deepSquatState.returnStableFrames = 0
            deepSquatState.bottomTooLongWarned = false
            repObservationContext.reset()
        }

        let bottomBand = deepSquatBottomBand(metrics)
        if deepSquatState.isActiveRep && bottomBand {
            deepSquatState.bottomStableFrames += 1
        } else if !bottomBand {
            deepSquatState.bottomStableFrames = 0
        }

        if stateChangesAllowed,
           deepSquatState.isActiveRep,
           !deepSquatState.bottomConfirmed,
           deepSquatState.bottomStableFrames >= deepSquatConfig.bottomStableFrames {
            deepSquatState.bottomConfirmed = true
            deepSquatState.bottomConfirmedFlexion = metrics.averageKneeFlexion
            deepSquatState.bottomConfirmedAt = timestamp
            deepSquatState.phase = .holding
        }

        if stateChangesAllowed,
           deepSquatState.bottomConfirmed,
           !deepSquatState.ascentEntered,
           metrics.averageKneeFlexion <= deepSquatState.bottomConfirmedFlexion - deepSquatConfig.ascentKneeFlexionDropFromBottom,
           deepSquatState.upwardFrames >= deepSquatConfig.ascentMovementFrames {
            deepSquatState.ascentEntered = true
            deepSquatState.phase = .lowering
        }

        if deepSquatState.bottomConfirmed,
           !deepSquatState.ascentEntered,
           !deepSquatState.bottomTooLongWarned,
           let bottomAt = deepSquatState.bottomConfirmedAt,
           timestamp - bottomAt > deepSquatConfig.bottomTooLongSeconds {
            deepSquatState.bottomTooLongWarned = true
            warnings.insert(.unstableHold)
            deepSquatState.currentWarnings.insert(.unstableHold)
            evaluateMovementRiskEvents(events: [(.unstableHold, .low)], now: timestamp, bypassConfidenceGate: metrics.confidenceGatePassed)
        }

        let returnPosture = metrics.averageKneeFlexion <= deepSquatConfig.completionMaxKneeFlexion &&
            metrics.hipDropNorm <= deepSquatConfig.completionMaxHipDropNorm &&
            metrics.torsoLeanDegrees <= deepSquatConfig.completionMaxTorsoLeanDegrees
        if deepSquatState.isActiveRep && returnPosture {
            deepSquatState.returnStableFrames += 1
        } else if !returnPosture {
            deepSquatState.returnStableFrames = 0
        }

        if stateChangesAllowed,
           deepSquatState.isActiveRep,
           deepSquatState.returnStableFrames >= deepSquatConfig.returnStableFrames {
            let duration = timestamp - (deepSquatState.repStartedAt ?? timestamp)
            let invalidRatio = Double(deepSquatState.invalidFramesDuringRep) / Double(max(1, deepSquatState.totalFramesDuringRep))
            if !deepSquatState.bottomConfirmed {
                failDeepSquatRep(reason: "bottom_not_confirmed", metrics: metrics, timestamp: timestamp)
            } else if !deepSquatState.ascentEntered {
                failDeepSquatRep(reason: "ascent_not_detected", metrics: metrics, timestamp: timestamp)
            } else if deepSquatState.maxAverageKneeFlexion < thresholds.deepEnoughKneeFlexion {
                failDeepSquatRep(reason: "knee_flexion_below_target", metrics: metrics, timestamp: timestamp)
            } else if deepSquatState.maxHipDropNorm < deepSquatConfig.noRepMinHipDropNorm {
                failDeepSquatRep(reason: "motion_too_small", metrics: metrics, timestamp: timestamp)
            } else if invalidRatio > 0.35 {
                failDeepSquatRep(reason: "tracking_invalid_too_long", metrics: metrics, timestamp: timestamp)
            } else if duration < deepSquatConfig.minRepDuration {
                failDeepSquatRep(reason: "rep_too_fast", metrics: metrics, timestamp: timestamp)
            } else if duration > deepSquatConfig.maxRepDuration {
                failDeepSquatRep(reason: "rep_too_slow", metrics: metrics, timestamp: timestamp)
            } else {
                completeDeepSquatRep(metrics: metrics, timestamp: timestamp)
            }
        } else if deepSquatState.isActiveRep,
                  let startedAt = deepSquatState.repStartedAt,
                  timestamp - startedAt > deepSquatConfig.maxRepDuration {
            failDeepSquatRep(reason: "rep_too_slow", metrics: metrics, timestamp: timestamp)
        }

        let progress = min(
            1,
            max(
                Double(metrics.averageKneeFlexion / max(1, thresholds.deepEnoughKneeFlexion)),
                Double(metrics.hipDropNorm / max(0.01, thresholds.deepEnoughHipDropNorm))
            ) * 0.5
            + min(1, Double(metrics.hipDropNorm / max(0.01, thresholds.deepEnoughHipDropNorm))) * 0.5
        )

        let phase = deepSquatState.phase
        let hint: String
        let debugReason: String
        if !metrics.confidenceGatePassed {
            hint = "Move fully into frame."
            debugReason = WarningType.outOfFrame.rawValue
        } else if warnings.contains(.trunkCompensation) {
            hint = "Keep your chest up."
            debugReason = WarningType.trunkCompensation.rawValue
        } else if warnings.contains(.asymmetry) {
            hint = "Try to keep both sides even."
            debugReason = WarningType.asymmetry.rawValue
        } else if warnings.contains(.unstableBase) {
            hint = "Keep your feet stable."
            debugReason = WarningType.unstableBase.rawValue
        } else if deepSquatState.bottomConfirmed && !deepSquatState.ascentEntered && deepSquatState.bottomTooLongWarned {
            hint = "Rise back up."
            debugReason = "bottom_timeout"
        } else if bottomBand && !deepSquatState.bottomConfirmed {
            hint = "Hold steady."
            debugReason = "bottom_stabilizing"
        } else if !deepSquatState.bottomConfirmed &&
                    (deepSquatConfig.lowerMoreKneeFlexionBand.contains(metrics.averageKneeFlexion) ||
                     deepSquatConfig.lowerMoreHipDropBand.contains(metrics.hipDropNorm)) {
            hint = "Lower a bit more."
            debugReason = WarningType.lowRange.rawValue
            warnings.insert(.lowRange)
        } else {
            switch phase {
            case .start:
                hint = startStable ? "Stand tall and prepare to squat." : "Stand tall to set your start posture."
            case .raising:
                hint = "Lower a bit more."
            case .holding:
                hint = deepSquatExcellentDepth(metrics) ? "Excellent depth. Hold steady." : "Hold steady."
            case .lowering:
                hint = "Rise back up."
            }
            debugReason = phase.rawValue
        }

        deepSquatState.phase = phase
        let repDuration = deepSquatState.repStartedAt.map { timestamp - $0 } ?? 0
        return MovementAnalysisSnapshot(
            repMetric: metrics.averageKneeFlexion,
            displayMetric: metrics.averageKneeFlexion,
            progress: progress,
            hint: hint,
            phase: phase,
            activeSide: nil,
            currentWarnings: warnings,
            holdProgress: deepSquatState.bottomConfirmed ? 1 : min(1, Double(deepSquatState.bottomStableFrames) / Double(max(1, deepSquatConfig.bottomStableFrames))),
            debugReason: debugReason,
            debugDetail: String(
                format: "src:%@ L:%.0f R:%.0f avg:%.0f drop:%.2f lean:%.0f sym:%.0f ax:%.2f ay:%.2f target:%.0f/%.2f/%.0f start:%@ bottom:%@ dur:%.1f rej:%@ c:%.2f/%.2f pause:%@",
                metrics.uses3DPath ? "3d" : "2d",
                metrics.leftKneeFlexion,
                metrics.rightKneeFlexion,
                metrics.averageKneeFlexion,
                metrics.hipDropNorm,
                metrics.torsoLeanDegrees,
                metrics.kneeFlexionDiff,
                metrics.ankleXDriftNorm,
                metrics.ankleYShiftNorm,
                thresholds.deepEnoughKneeFlexion,
                thresholds.deepEnoughHipDropNorm,
                thresholds.torsoLeanLimit,
                startStable ? "y" : "n",
                deepSquatState.bottomConfirmed ? "y" : "n",
                repDuration,
                debugReason,
                metrics.minConfidence,
                metrics.averageConfidence,
                safetyPauseState == nil ? "n" : "y"
            )
        )
    }

    private func analyzeActiveStraightLegRaise(
        profile: ExerciseProfile,
        points: [VNHumanBodyPoseObservation.JointName: CGPoint]
    ) -> MovementAnalysisSnapshot? {
        guard
            let leftHip = points[.leftHip],
            let rightHip = points[.rightHip],
            let leftAnkle = points[.leftAnkle],
            let rightAnkle = points[.rightAnkle],
            let hipsMid = midpoint(points[.leftHip], points[.rightHip]),
            let leftKneeAngle = angle(.leftHip, .leftKnee, .leftAnkle, in: points),
            let rightKneeAngle = angle(.rightHip, .rightKnee, .rightAnkle, in: points)
        else {
            return nil
        }

        let shouldersMid = shoulderReferencePoint(in: points)
        let leftRaise = legRaiseDegrees(hip: leftHip, ankle: leftAnkle)
        let rightRaise = legRaiseDegrees(hip: rightHip, ankle: rightAnkle)
        guard let side = resolveASLRSide(
            leftRaiseAngle: leftRaise,
            rightRaiseAngle: rightRaise,
            profile: profile
        ) else {
            return MovementAnalysisSnapshot(
                repMetric: 0,
                displayMetric: 0,
                progress: 0,
                hint: "Settle both legs long on the floor.",
                phase: .start,
                activeSide: nil,
                currentWarnings: [],
                holdProgress: 0,
                debugReason: "waiting_for_side",
                debugDetail: String(format: "L:%.0f R:%.0f", leftRaise, rightRaise)
            )
        }

        let workingRaise = side == .left ? leftRaise : rightRaise
        let supportRaise = side == .left ? rightRaise : leftRaise
        let workingKnee = side == .left ? leftKneeAngle : rightKneeAngle
        let supportAnkle = side == .left ? rightAnkle : leftAnkle
        let supportBaselineY = side == .left
            ? exerciseCalibration.aslrRightAnkleBaselineY
            : exerciseCalibration.aslrLeftAnkleBaselineY
        let supportAnkleDrift = supportBaselineY.map { abs(supportAnkle.y - $0) } ?? 0
        let pelvisTiltRatio = abs((leftHip.y - rightHip.y)) / torsoLength(in: points)
        let torsoLean = torsoLeanDegrees(shouldersMid: shouldersMid, hipsMid: hipsMid)

        let phase = nextMovementPhase(
            angle: workingRaise,
            previousAngle: lastAngle,
            targets: profile.engine.angleTargets
        )
        let progress = max(
            0,
            min(1, Double(workingRaise / max(10, profile.engine.angleTargets.targetBand.upperBound)))
        )

        var warnings: Set<WarningType> = []
        let quality = profile.engine.qualityRules
        if workingKnee < quality.kneeStraightMinimumAngle && workingRaise >= 20 {
            warnings.insert(.kneeBent)
        }
        if supportRaise > quality.supportLimbLiftTolerance || supportAnkleDrift > quality.baseInstabilityTolerance {
            warnings.insert(.unstableBase)
        }
        if pelvisTiltRatio > quality.pelvisDriftTolerance || torsoLean > quality.torsoLeanTolerance {
            warnings.insert(.trunkCompensation)
        }

        let hint: String
        let debugReason: String
        if warnings.contains(.kneeBent) {
            hint = "Keep your knee straight."
            debugReason = WarningType.kneeBent.rawValue
        } else if warnings.contains(.unstableBase) {
            hint = "Keep the other leg still."
            debugReason = WarningType.unstableBase.rawValue
        } else if warnings.contains(.trunkCompensation) {
            hint = "Keep your hips steady."
            debugReason = WarningType.trunkCompensation.rawValue
        } else {
            switch phase {
            case .start:
                hint = "Set your \(side.displayName.lowercased()) leg and prepare to lift."
            case .raising:
                hint = progress < 0.9 ? "Lift higher." : "Hold the position."
            case .holding:
                hint = "Hold the position."
            case .lowering:
                hint = "Lower slowly."
            }
            debugReason = phase.rawValue
        }

        return MovementAnalysisSnapshot(
            repMetric: workingRaise,
            displayMetric: workingRaise,
            progress: progress,
            hint: hint,
            phase: phase,
            activeSide: side,
            currentWarnings: warnings,
            holdProgress: 0,
            debugReason: debugReason,
            debugDetail: String(
                format: "leg:%.0f knee:%.0f other:%.0f pelv:%.2f",
                workingRaise,
                workingKnee,
                supportRaise,
                pelvisTiltRatio
            )
        )
    }

    private func analyzeMovement(
        profile: ExerciseProfile,
        points: [VNHumanBodyPoseObservation.JointName: CGPoint],
        confidences: [VNHumanBodyPoseObservation.JointName: Float]? = nil,
        timestamp: CFTimeInterval = CACurrentMediaTime(),
        deepSquat3DObservation: VNHumanBodyPose3DObservation? = nil
    ) -> MovementAnalysisSnapshot? {
        updateExerciseCalibration(for: profile, points: points)

        switch profile.engine.movementKind {
        case .shoulderRaise, .sitToStand, .heelRaise:
            return analyzeSimpleAngleExercise(profile: profile, points: points)
        case .deepSquat:
            return analyzeDeepSquat(
                profile: profile,
                points: points,
                confidences: confidences,
                timestamp: timestamp,
                deepSquat3DObservation: deepSquat3DObservation
            )
        case .activeStraightLegRaise:
            return analyzeActiveStraightLegRaise(profile: profile, points: points)
        }
    }

    private func process(
        observation: VNHumanBodyPoseObservation,
        deepSquat3DObservation: VNHumanBodyPose3DObservation? = nil
    ) {
        guard let points = try? observation.recognizedPoints(.all) else {
            handleNoObservation()
            return
        }

        let profile = activeProfile
        let warningRules = profile.engine.warningRules
        let trackingGateJoints = trackingConfidenceJoints(for: profile)

        let allJoints: [VNHumanBodyPoseObservation.JointName] = [
            .root, .neck,
            .nose, .leftEye, .rightEye, .leftEar, .rightEar,
            .leftShoulder, .rightShoulder, .leftElbow, .rightElbow, .leftWrist, .rightWrist,
            .leftHip, .rightHip, .leftKnee, .rightKnee, .leftAnkle, .rightAnkle
        ]

        var overlayPoints: [VNHumanBodyPoseObservation.JointName: CGPoint] = [:]
        var presencePoints: [VNHumanBodyPoseObservation.JointName: CGPoint] = [:]
        var trackingPoints: [VNHumanBodyPoseObservation.JointName: CGPoint] = [:]
        var trackingConfidences: [VNHumanBodyPoseObservation.JointName: Float] = [:]
        var requiredJointConfidences: [VNHumanBodyPoseObservation.JointName: Float] = [:]
        let presenceConfidenceThreshold = max(warningRules.minOverlayConfidence, trackingJointPresentThreshold)

        for j in allJoints {
            guard let p = points[j] else { continue }
            let mapped = CGPoint(x: CGFloat(p.x), y: 1 - CGFloat(p.y))

            if p.confidence >= warningRules.minOverlayConfidence {
                overlayPoints[j] = mapped
            }
            if p.confidence >= presenceConfidenceThreshold {
                presencePoints[j] = mapped
            }
            if p.confidence >= warningRules.minTrackingConfidence {
                trackingPoints[j] = mapped
                trackingConfidences[j] = p.confidence
            }
        }

        for joint in trackingGateJoints {
            if let confidence = points[joint]?.confidence {
                requiredJointConfidences[joint] = confidence
            }
        }

        noteDeepSquatRequiredJointDiagnostics(
            recognizedPoints: points,
            requiredJoints: trackingGateJoints
        )

        let presence = bodyPresenceEvaluation(from: presencePoints, profile: profile)
        let bodyInFrame = updatePresenceState(candidatePresent: presence.isPresent)

        let timestamp = CACurrentMediaTime()
        updateTrackingConfidenceSummary(
            requiredJoints: trackingGateJoints,
            recognizedPoints: points,
            timestamp: timestamp
        )
        updateMovementWarningConfidenceGate(
            confidences: requiredJointConfidences,
            requiredJoints: trackingGateJoints,
            timestamp: timestamp
        )
        updateTrackingGuidance(now: timestamp, bodyInFrame: bodyInFrame)
        handleTrackingLossProgress(bodyInFrame: bodyInFrame)
#if DEBUG
        debugLastOverlayJointCount = overlayPoints.count
        debugLastTrackingJointCount = trackingPoints.count
        debugLastPresenceCandidate = presence.isPresent
        debugLastTrackingRejectReason = presence.isPresent ? "tracking:accepted" : "tracking:\(presence.reason)"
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
                self.currentPoints = overlayPoints
                self.displayAngle = 0
                self.angleProgress = 0
                self.movementPhase = .start
                self.holdProgress = 0
                self.holdSecondsRemaining = self.activeProfile.engine.repRules.requiredHoldSeconds
                self.hint = self.trackingGuidanceBody.isEmpty
                    ? "Stand still while tracking initializes."
                    : self.trackingGuidanceBody
            }
            holdPhaseStartTime = nil
            repAnalyzer.reset()
#if DEBUG
            logTrackingDiagnosticsIfNeeded(timestamp: timestamp)
#endif
            return
        }

        appendPoseWindowFrame(
            points: trackingPoints,
            confidences: trackingConfidences,
            timestamp: timestamp
        )
        _ = runSafetyInferenceIfNeeded(timestamp: timestamp)

        let analysis = analyzeMovement(
            profile: profile,
            points: trackingPoints,
            confidences: trackingConfidences,
            timestamp: timestamp,
            deepSquat3DObservation: deepSquat3DObservation
        )
        let metric = analysis?.repMetric ?? 0
        let hasReliableAngle = analysis != nil

#if DEBUG
        if let analysis {
            debugLastTrackingRejectReason = "analysis:\(analysis.debugReason)"
        } else {
            debugLastTrackingRejectReason = "analysis:missing_joints"
        }
#endif

        if profile.engine.movementKind == .deepSquat {
            if isSessionActive, let analysis {
                repObservationContext.merge(analysis)
            }
            if let rep = deepSquatState.pendingCompletedRep {
                let metrics = deepSquatState.pendingCompletedMetrics
                deepSquatState.pendingCompletedRep = nil
                deepSquatState.pendingCompletedMetrics = nil
                handleRepCompleted(rep, metrics: metrics)
            }
            if let reason = deepSquatState.pendingFailedReason {
                let metrics = deepSquatState.pendingFailedMetrics
                deepSquatState.pendingFailedReason = nil
                deepSquatState.pendingFailedMetrics = nil
                recordInteractionEvent(
                    .repFailed,
                    message: reason,
                    metrics: metrics
                )
            }
        } else if isSessionActive && hasReliableAngle && repResumeGate.allows(sampleAt: timestamp) {
            let wasInRep = repAnalyzer.inRep
            if wasInRep, let analysis {
                repObservationContext.merge(analysis)
            }
            repAnalyzer.addSample(angle: metric, time: timestamp)
            if !wasInRep, repAnalyzer.inRep, let analysis {
                repObservationContext.merge(analysis)
            }
        }

        let nextPhase = analysis?.phase ?? .start
        updateHoldTiming(for: nextPhase, timestamp: timestamp)

        DispatchQueue.main.async {
            self.currentPoints = overlayPoints
            self.displayAngle = analysis?.displayMetric ?? 0
            self.angleProgress = analysis?.progress ?? 0
            self.hint = analysis?.hint ?? "Keep your full body centered so tracking stays accurate."
            self.activeExerciseSideLabel = analysis?.activeSide?.displayName
            self.updateMovementPhase(angle: metric, targets: profile.engine.angleTargets)
#if DEBUG
            self.mlDebugExerciseLine = String(
                format: "ex:%@ phase:%@ metric:%.1f prog:%d%% side:%@ warn:%@ det:%@ src:%@",
                self.exercise.displayName,
                nextPhase.rawValue,
                analysis?.displayMetric ?? 0,
                Int((analysis?.progress ?? 0) * 100),
                analysis?.activeSide?.rawValue ?? "-",
                analysis?.debugReason ?? "-",
                analysis?.debugDetail ?? "-",
                self.exercise == .deepSquat ? self.deepSquatVisionModeDebug : "2d"
            )
#endif
        }
#if DEBUG
        logTrackingDiagnosticsIfNeeded(timestamp: timestamp)
#endif
    }

    private func handleNoObservation() {
        let bodyInFrame = updatePresenceState(candidatePresent: false)

        let timestamp = CACurrentMediaTime()
        updateTrackingConfidenceSummaryForNoObservation(
            requiredJoints: trackingConfidenceJoints(for: activeProfile),
            timestamp: timestamp
        )
        movementWarningConfidenceGateOpen = false
        requiredJointConfidenceGateStart = nil
        requiredJointsStableSecondsLive = 0
        updateTrackingGuidance(now: timestamp, bodyInFrame: bodyInFrame)
        handleTrackingLossProgress(bodyInFrame: bodyInFrame)
#if DEBUG
        debugLastTrackingRejectReason = "vision:no_observation"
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
                self.holdProgress = 0
                self.holdSecondsRemaining = self.activeProfile.engine.repRules.requiredHoldSeconds
                self.hint = self.trackingGuidanceBody.isEmpty
                    ? "Stand still while tracking initializes."
                    : self.trackingGuidanceBody
            }
            holdPhaseStartTime = nil
            repAnalyzer.reset()
        }
#if DEBUG
        logTrackingDiagnosticsIfNeeded(timestamp: timestamp)
#endif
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

    private func bodyPresenceEvaluation(
        from points: [VNHumanBodyPoseObservation.JointName: CGPoint],
        profile: ExerciseProfile
    ) -> BodyPresenceEvaluation {
        // Each exercise asks for a different body shape. A shoulder raise can proceed
        // with upper-body evidence, while a squat must see hips, knees, ankles, and
        // shoulders before any lower-body coaching is trusted.
        let focusJoints = presenceJoints(for: profile)
        let minimumFocusMatches = minimumPresenceJointCount(for: profile)
        let focusMatchCount = focusJoints.reduce(0) { count, joint in
            count + (points[joint] == nil ? 0 : 1)
        }
        guard focusMatchCount >= minimumFocusMatches else {
            return BodyPresenceEvaluation(
                isPresent: false,
                reason: "focus_\(focusMatchCount)/\(minimumFocusMatches)"
            )
        }

        let torsoJoints: [VNHumanBodyPoseObservation.JointName] = [
            .neck, .root, .leftShoulder, .rightShoulder, .leftHip, .rightHip
        ]
        let torsoCount = torsoJoints.reduce(0) { count, joint in
            count + (points[joint] == nil ? 0 : 1)
        }

        guard points.count >= max(minTrackingJoints, minimumFocusMatches) else {
            return BodyPresenceEvaluation(isPresent: false, reason: "point_count")
        }

        let shoulderCount = [points[.leftShoulder], points[.rightShoulder]]
            .reduce(0) { $0 + ($1 == nil ? 0 : 1) }
        let hipCount = [points[.leftHip], points[.rightHip]]
            .reduce(0) { $0 + ($1 == nil ? 0 : 1) }
        let kneeCount = [points[.leftKnee], points[.rightKnee]]
            .reduce(0) { $0 + ($1 == nil ? 0 : 1) }
        let ankleCount = [points[.leftAnkle], points[.rightAnkle]]
            .reduce(0) { $0 + ($1 == nil ? 0 : 1) }
        let hasNeck = points[.neck] != nil
        let hasRoot = points[.root] != nil

        switch profile.engine.movementKind {
        case .deepSquat:
            guard hipCount >= 2 else {
                return BodyPresenceEvaluation(isPresent: false, reason: "hips")
            }
            guard kneeCount >= 2 else {
                return BodyPresenceEvaluation(isPresent: false, reason: "knees")
            }
            guard ankleCount >= 2 else {
                return BodyPresenceEvaluation(isPresent: false, reason: "ankles")
            }
            guard shoulderCount >= 2 else {
                return BodyPresenceEvaluation(isPresent: false, reason: "shoulders")
            }
        case .activeStraightLegRaise:
            guard hipCount >= 2 else {
                return BodyPresenceEvaluation(isPresent: false, reason: "hips")
            }
            guard kneeCount + ankleCount >= 3 else {
                return BodyPresenceEvaluation(isPresent: false, reason: "legs")
            }
            guard hasRoot || torsoCount >= 2 else {
                return BodyPresenceEvaluation(isPresent: false, reason: "torso")
            }
        case .shoulderRaise:
            guard shoulderCount >= 1, hipCount >= 1 else {
                return BodyPresenceEvaluation(isPresent: false, reason: "upper_body")
            }
        case .sitToStand, .heelRaise:
            guard (shoulderCount >= 1 || hasNeck), hipCount >= 1 else {
                return BodyPresenceEvaluation(isPresent: false, reason: "torso")
            }
            guard kneeCount >= 1 else {
                return BodyPresenceEvaluation(isPresent: false, reason: "knees")
            }
        }

        let xs = points.values.map(\.x)
        let ys = points.values.map(\.y)
        guard let minX = xs.min(),
              let maxX = xs.max(),
              let minY = ys.min(),
              let maxY = ys.max() else {
            return BodyPresenceEvaluation(isPresent: false, reason: "bounds")
        }

        let width = maxX - minX
        let height = maxY - minY
        let area = width * height
        let centerX = (minX + maxX) / 2
        let centerY = (minY + maxY) / 2

        switch profile.engine.movementKind {
        case .activeStraightLegRaise:
            guard max(width, height) >= 0.40 else {
                return BodyPresenceEvaluation(isPresent: false, reason: "span")
            }
            guard area >= 0.020 else {
                return BodyPresenceEvaluation(isPresent: false, reason: "area")
            }
            guard centerX >= 0.02 && centerX <= 0.98 else {
                return BodyPresenceEvaluation(isPresent: false, reason: "center_x")
            }
            guard centerY >= 0.02 && centerY <= 0.98 else {
                return BodyPresenceEvaluation(isPresent: false, reason: "center_y")
            }
        case .deepSquat:
            guard width >= 0.12 else {
                return BodyPresenceEvaluation(isPresent: false, reason: "width")
            }
            guard height >= 0.16 else {
                return BodyPresenceEvaluation(isPresent: false, reason: "height")
            }
            guard area >= 0.028 else {
                return BodyPresenceEvaluation(isPresent: false, reason: "area")
            }
            guard centerX >= minCenterInset && centerX <= 1 - minCenterInset else {
                return BodyPresenceEvaluation(isPresent: false, reason: "center_x")
            }
            guard centerY >= 0.03 && centerY <= 0.97 else {
                return BodyPresenceEvaluation(isPresent: false, reason: "center_y")
            }
        case .shoulderRaise, .sitToStand, .heelRaise:
            guard width >= minBodyWidth else {
                return BodyPresenceEvaluation(isPresent: false, reason: "width")
            }
            guard height >= minBodyHeight else {
                return BodyPresenceEvaluation(isPresent: false, reason: "height")
            }
            guard area >= minBodyArea else {
                return BodyPresenceEvaluation(isPresent: false, reason: "area")
            }
            guard centerX >= minCenterInset && centerX <= 1 - minCenterInset else {
                return BodyPresenceEvaluation(isPresent: false, reason: "center_x")
            }
            guard centerY >= minCenterInset && centerY <= 1 - minCenterInset else {
                return BodyPresenceEvaluation(isPresent: false, reason: "center_y")
            }
        }

        return BodyPresenceEvaluation(isPresent: true, reason: "accepted")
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
            recordInteractionEvent(
                .poorTracking,
                message: trackingGuidanceBody,
                trackingIssue: trackingIssueTypeInternal.rawValue
            )
            recordInteractionEvent(
                .trackingWarningShown,
                message: trackingGuidanceBody,
                trackingIssue: trackingIssueTypeInternal.rawValue
            )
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

    private func nextMovementPhase(angle: CGFloat, previousAngle: CGFloat, targets: AngleTargets) -> MovementPhase {
        let up = targets.upThreshold
        let down = targets.downThreshold

        let increasing = angle > previousAngle + 2
        let decreasing = angle < previousAngle - 2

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

        return next
    }

    private func updateMovementPhase(angle: CGFloat, targets: AngleTargets) {
        let next = nextMovementPhase(angle: angle, previousAngle: lastAngle, targets: targets)
        movementPhase = next
        lastAngle = angle
    }

    private func updateHoldTiming(for phase: MovementPhase, timestamp: CFTimeInterval) {
        let required = activeProfile.engine.repRules.requiredHoldSeconds
        guard required > 0 else {
            holdPhaseStartTime = nil
            DispatchQueue.main.async {
                self.holdProgress = 0
                self.holdSecondsRemaining = 0
            }
            return
        }

        guard phase == .holding else {
            holdPhaseStartTime = nil
            DispatchQueue.main.async {
                self.holdProgress = 0
                self.holdSecondsRemaining = required
            }
            return
        }

        if holdPhaseStartTime == nil {
            holdPhaseStartTime = timestamp
        }

        let elapsed = max(0, timestamp - (holdPhaseStartTime ?? timestamp))
        let progress = min(1, elapsed / required)
        let remaining = max(0, required - elapsed)
        DispatchQueue.main.async {
            self.holdProgress = progress
            self.holdSecondsRemaining = remaining
        }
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
        // Temporal classification only runs after enough frames have accumulated.
        // The app treats stale or unavailable inference as non-fatal and continues
        // with rule-based safety rather than blocking the exercise.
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

        let classifier = struggleClassifier
        let prediction = classifier.predict(window: window)
        let modelAvailable = classifier.isAvailable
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
            self.isMLModelAvailable = modelAvailable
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

        // One pause trigger should produce one therapist event. Without this guard a
        // sustained unsafe label could spam the backend every inference tick.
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
            warningSnapshot: warningCountsAsStringKeys(),
            details: nil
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
        interactionEventsInternal = []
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

        // Session review logs are append-only JSONL records. That makes prototype
        // therapist review and offline analysis simple without requiring a live backend.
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
            interactionEvents: interactionEventsInternal,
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
        recordInteractionEvent(
            .warningTriggered,
            message: type.rawValue,
            trackingIssue: source == .tracking ? trackingIssueTypeInternal.rawValue : nil,
            activeSide: repObservationContext.activeSide?.rawValue
        )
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
        case .asymmetry, .trunkCompensation, .unstableBase:
            return rep.score <= 55 ? .medium : .low
        case .kneeBent:
            return rep.score <= 55 ? .high : .medium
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

        let reliableCount = requiredJoints.reduce(0) { count, joint in
            guard let confidence = confidences[joint], confidence >= confidenceThreshold else {
                return count
            }
            return count + 1
        }
        let minimumReliableCount = max(3, Int(ceil(Double(requiredJoints.count) * 0.72)))
        let hasReliableConfidence = reliableCount >= minimumReliableCount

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

    private func enrichedRepMetrics(from rep: RepMetrics) -> RepMetrics {
        var enriched = rep
        let mergedWarnings = Set(rep.warnings).union(repObservationContext.warnings)
        enriched.warnings = Array(mergedWarnings)
        enriched.activeSide = repObservationContext.activeSide
        enriched.progressPercent = Int(round(repObservationContext.highestProgress * 100))

        var scorePenalty = 0
        if mergedWarnings.contains(.asymmetry) { scorePenalty += 10 }
        if mergedWarnings.contains(.trunkCompensation) { scorePenalty += 12 }
        if mergedWarnings.contains(.kneeBent) { scorePenalty += 14 }
        if mergedWarnings.contains(.unstableBase) { scorePenalty += 10 }
        enriched.score = max(0, enriched.score - scorePenalty)

        let orderedWarnings = WarningType.allCases.filter { mergedWarnings.contains($0) }
        let customMessages = orderedWarnings.compactMap {
            warningMessage(for: $0, side: repObservationContext.activeSide)
        }

        if !customMessages.isEmpty {
            enriched.label = customMessages.joined(separator: " ")
        } else if !repObservationContext.latestHint.isEmpty {
            enriched.label = repObservationContext.latestHint
        }

        return enriched
    }

    private func warningMessage(for warning: WarningType, side: ExerciseSide?) -> String? {
        switch (exercise, warning) {
        case (.deepSquat, .lowRange):
            return "Lower a bit more."
        case (.deepSquat, .trunkCompensation):
            return "Keep your chest up."
        case (.deepSquat, .asymmetry):
            return "Try to keep both sides even."
        case (.deepSquat, .unstableHold):
            return "Hold steady."
        case (.deepSquat, .unstableBase):
            return "Keep both feet grounded."
        case (.deepSquat, .tooFast):
            return "Control the squat a little more."
        case (.activeStraightLegRaise, .lowRange):
            return "Lift higher."
        case (.activeStraightLegRaise, .kneeBent):
            return "Keep your knee straight."
        case (.activeStraightLegRaise, .tooFast):
            return "Lower slowly."
        case (.activeStraightLegRaise, .unstableHold):
            return "Hold the position."
        case (.activeStraightLegRaise, .unstableBase):
            return "Keep the other leg still."
        case (.activeStraightLegRaise, .trunkCompensation):
            return side.map { "Keep your \($0.displayName.lowercased()) side steady." } ?? "Keep your hips steady."
        case (_, .tooFast):
            return "Slow the movement slightly."
        case (_, .tooSlow):
            return "Move a little more smoothly."
        case (_, .unstableHold):
            return "Hold the position steadily."
        case (_, .lowRange):
            return "Reach a little more."
        case (_, .highRange):
            return "Keep the top range controlled."
        case (_, .outOfFrame):
            return trackingGuidanceBody
        case (_, .asymmetry):
            return "Try to keep both sides even."
        case (_, .trunkCompensation):
            return "Keep your trunk steady."
        case (_, .kneeBent):
            return "Keep your knee straight."
        case (_, .unstableBase):
            return "Stay steady through the base."
        }
    }

#if DEBUG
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
            format: "track %@ fps:%.1f obs:%d body:%@ avg:%.2f miss:%.2f goodAge:%@ rej:%@",
            issue,
            debugApproxFrameRate,
            debugLastVisionObservationCount,
            bodyInFrameInternal ? "y" : "n",
            avgConf,
            missingRatio,
            lastGoodAgeString,
            debugLastTrackingRejectReason
        )
    }

    private func logTrackingDiagnosticsIfNeeded(timestamp: CFTimeInterval) {
        guard (timestamp - lastTrackingLogTime) >= 1.0 else { return }
        print(
            String(
                format: "[Tracking] ex=%@ fps=%.1f obs=%d overlay=%d track=%d body=%@ gate=%@ avg=%.2f min=%.2f miss=%.2f rej=%@",
                activeProfile.name,
                debugApproxFrameRate,
                debugLastVisionObservationCount,
                debugLastOverlayJointCount,
                debugLastTrackingJointCount,
                bodyInFrameInternal ? "y" : "n",
                trackingGatePassedInternal ? "y" : "n",
                requiredJointsRollingAvgConfidence,
                requiredJointsRollingMinConfidence,
                requiredJointsRollingMissingRatio,
                debugLastTrackingRejectReason
            )
        )
        if activeProfile.engine.movementKind == .deepSquat {
            print(
                String(
                    format: "[DeepSquatVision] mode=%@ req=%@ orient=%@ capture=%@ frame=%@ fallback=%@ obs3d=%.2f missing=%@ joints=%@",
                    deepSquatVisionModeDebug,
                    deepSquatVisionRequestDebug,
                    deepSquatVisionOrientationDebug,
                    deepSquatCaptureMetadataDebug,
                    deepSquatFrameAspectDebug,
                    deepSquatVisionFallbackReason,
                    deepSquat3DObservationConfidenceDebug,
                    deepSquatMissingRequiredJointsDebug,
                    deepSquatConfidenceSummaryDebug
                )
            )
        }
        lastTrackingLogTime = timestamp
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
#endif

    private func evaluateRiskPatterns(using rep: RepMetrics, bypassConfidenceGate: Bool = false) {
        let now = CACurrentMediaTime()

        let movementWarnings = Set(
            rep.warnings.filter {
                $0 == .lowRange ||
                $0 == .highRange ||
                $0 == .tooFast ||
                $0 == .tooSlow ||
                $0 == .unstableHold ||
                $0 == .asymmetry ||
                $0 == .trunkCompensation ||
                $0 == .kneeBent ||
                $0 == .unstableBase
            }
        )
        let events = movementWarnings.map { warning in
            (type: warning, severity: movementSeverity(for: warning, rep: rep))
        }

        evaluateMovementRiskEvents(events: events, now: now, bypassConfidenceGate: bypassConfidenceGate)
    }

    private func evaluateMovementRiskEvents(
        events: [(type: WarningType, severity: MovementWarningSeverity)],
        now: CFTimeInterval,
        bypassConfidenceGate: Bool
    ) {
        // Pain prompts are driven by movement-risk events, not by tracking loss alone.
        // If the camera cannot see the user, the correct response is tracking guidance,
        // not implying that the user is in pain.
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
        resetDeepSquatVisionRuntime()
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
