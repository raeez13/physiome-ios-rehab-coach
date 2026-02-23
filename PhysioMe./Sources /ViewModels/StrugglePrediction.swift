//
//  StrugglePrediction.swift
//  PhysioMe.
//

import Foundation

enum StruggleLabel: String, CaseIterable, Codable {
    case ok = "OK"
    case struggle = "STRUGGLE"
    case unsafe = "UNSAFE"
}

enum StrugglePredictionSource: String, Codable {
    case model
    case heuristicFallback
    case unavailable
}

struct StrugglePrediction: Equatable {
    let label: StruggleLabel
    let confidence: Float
    let riskType: String?
    let source: StrugglePredictionSource

    static let unavailable = StrugglePrediction(
        label: .ok,
        confidence: 0,
        riskType: nil,
        source: .unavailable
    )
}

struct SafetyPauseState: Identifiable, Equatable {
    let id = UUID()
    let label: StruggleLabel
    let confidence: Float
    let reasonText: String
    let triggeredAt: Date
    let sustainedDurationMs: Int
    var restSecondsRemaining: Int
    var hasStartedRestCountdown: Bool
    var clearanceReady: Bool
    var canResume: Bool
}

enum SafetyPainReport: String, CaseIterable, Codable {
    case mild = "MILD"
    case moderate = "MODERATE"
    case severe = "SEVERE"
}

struct PauseTriggerContext: Equatable {
    let triggerId: String
    let triggeredAt: Date
    let modelLabel: StruggleLabel
    var confidencePeak: Float
}
