//
//  SessionEventServices.swift
//  PhysioMe.
//
//  Created by Codex on 22/02/2026.
//

import Foundation

struct TherapistPainEvent: Codable, Identifiable {
    let id: String
    let sessionId: String
    let exerciseName: String
    let timestamp: Date
    let level: String
    let reason: String
    let warningSnapshot: [String: Int]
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
