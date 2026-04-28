//
//  SessionEventServices.swift
//  PhysioMe.
//
//  Created by Codex on 22/02/2026.
//

import Foundation

enum SessionInteractionEventType: String, Codable, CaseIterable {
    case exerciseStarted = "exercise_started"
    case repCompleted = "rep_completed"
    case repFailed = "rep_failed"
    case holdCompleted = "hold_completed"
    case exerciseFinished = "exercise_finished"
    case warningTriggered = "warning_triggered"
    case poorTracking = "poor_tracking"
    case manualPauseTapped = "manual_pause_tapped"
    case gesturePauseStarted = "gesture_pause_started"
    case gesturePauseProgressed = "gesture_pause_progressed"
    case gesturePauseCancelled = "gesture_pause_cancelled"
    case gesturePauseConfirmed = "gesture_pause_confirmed"
    case sessionPaused = "session_paused"
    case pauseSheetOpened = "pause_sheet_opened"
    case painReportStarted = "pain_report_started"
    case painReportSubmitted = "pain_report_submitted"
    case difficultyHelpOpened = "difficulty_help_opened"
    case difficultyChangesApplied = "difficulty_changes_applied"
    case breakStarted = "break_started"
    case breakResumed = "break_resumed"
    case trackingWarningShown = "tracking_warning_shown"
    case sessionResumed = "session_resumed"
    case sessionEndedFromSafetyFlow = "session_ended_from_safety_flow"
}

enum PauseActionSheetSource: String, Codable, Equatable {
    case manual
    case gesture
}

struct DetailedPainReport: Codable, Equatable {
    let bodyArea: String
    let painScore: Int
    let feelingType: String
    let onset: String
    let notes: String?
}

struct DifficultyAdjustmentSelection: Codable, Equatable {
    var slowPace: Bool = false
    var reduceReps: Bool = false
    var shortRest: Bool = false
    var easierVersion: Bool = false

    var hasSelection: Bool {
        slowPace || reduceReps || shortRest || easierVersion
    }

    var selectedOptionKeys: [String] {
        var output: [String] = []
        if slowPace { output.append("slow_pace") }
        if reduceReps { output.append("reduce_reps") }
        if shortRest { output.append("short_rest") }
        if easierVersion { output.append("easier_version") }
        return output
    }
}

struct SessionInteractionEvent: Codable, Identifiable {
    let id: String
    let sessionId: String
    let timestamp: Date
    let type: String
    let source: String?
    let pauseReason: String?
    let message: String?
    let gestureProgress: Double?
    let trackingIssue: String?
    let bodyArea: String?
    let painScore: Int?
    let feelingType: String?
    let onset: String?
    let notes: String?
    let difficultyAdjustments: [String]?
    let breakDurationSeconds: Int?
    let activeSide: String?
    let repNumber: Int?
    let metrics: [String: Double]?
}

struct TherapistPainEvent: Codable, Identifiable {
    let id: String
    let sessionId: String
    let exerciseName: String
    let timestamp: Date
    let level: String
    let reason: String
    let warningSnapshot: [String: Int]
    let details: DetailedPainReport?
}

struct SessionReviewRecord: Codable, Identifiable {
    let id: String
    let sessionId: String
    let exerciseName: String
    let startedAt: Date
    let endedAt: Date
    let completionStatus: String
    let warningCountsByType: [String: Int]
    let pauseTimestamps: [Date]
    let trackingLossTimestamps: [Date]
    let painEvents: [TherapistPainEvent]
    let interactionEvents: [SessionInteractionEvent]
    let completedReps: Int
    let targetReps: Int
}

final class TherapistEventService {
    static let shared = TherapistEventService()

    private let queue = DispatchQueue(label: "therapist.event.service.queue")
    private let fileURL: URL

    private init() {
        let baseDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        fileURL = baseDir.appendingPathComponent("therapist_pain_events.jsonl")
    }

    func sendPainEvent(_ event: TherapistPainEvent) {
        // Local JSONL keeps the prototype review trail available even when no backend
        // service is running during a demo or viva.
        append(event, to: fileURL)
    }

    private func append<T: Encodable>(_ value: T, to url: URL) {
        queue.async {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601

            guard let payload = try? encoder.encode(value) else { return }
            guard let lineBreak = "\n".data(using: .utf8) else { return }

            do {
                if FileManager.default.fileExists(atPath: url.path) == false {
                    try Data().write(to: url, options: .atomic)
                }

                let handle = try FileHandle(forWritingTo: url)
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: payload)
                try handle.write(contentsOf: lineBreak)
            } catch {
                print("TherapistEventService append failed: \(error)")
            }
        }
    }
}

final class SessionReviewStore {
    static let shared = SessionReviewStore()

    private let queue = DispatchQueue(label: "session.review.store.queue")
    private let fileURL: URL

    private init() {
        let baseDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        fileURL = baseDir.appendingPathComponent("session_review_logs.jsonl")
    }

    func append(_ record: SessionReviewRecord) {
        // Append-only logs are intentionally simple: every session leaves a structured
        // review record that can be replayed, inspected, or imported into later tooling.
        queue.async {
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601

            guard let payload = try? encoder.encode(record) else { return }
            guard let lineBreak = "\n".data(using: .utf8) else { return }

            do {
                if FileManager.default.fileExists(atPath: self.fileURL.path) == false {
                    try Data().write(to: self.fileURL, options: .atomic)
                }

                let handle = try FileHandle(forWritingTo: self.fileURL)
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: payload)
                try handle.write(contentsOf: lineBreak)
            } catch {
                print("SessionReviewStore append failed: \(error)")
            }
        }
    }
}
