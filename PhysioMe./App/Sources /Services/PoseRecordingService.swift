#if DEBUG
//
//  PoseRecordingService.swift
//  PhysioMe.
//

import Foundation
import Vision
import CoreGraphics

enum PoseRecordingLabel: String, CaseIterable {
    case ok = "OK"
    case struggle = "STRUGGLE"
    case unsafe = "UNSAFE"
}

private struct PoseJointRecord: Codable {
    let x: Double
    let y: Double
    let confidence: Float
}

private struct PoseFrameRecord: Codable {
    let timestamp: TimeInterval
    let joints: [String: PoseJointRecord]
}

private struct PoseWindowRecording: Codable {
    let exerciseName: String
    let label: String
    let timestampStart: TimeInterval
    let timestampEnd: TimeInterval
    let fps: Double
    let jointOrder: [String]
    let normalizedKeypoints: [Double]
    let rawKeypoints: [PoseFrameRecord]
}

final class PoseRecordingService {
    static let shared = PoseRecordingService()

    private let fileManager = FileManager.default

    private init() {}

    private var recordingsDirectory: URL {
        let base = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        let directory = base.appendingPathComponent("pose_recordings", isDirectory: true)

        if !fileManager.fileExists(atPath: directory.path) {
            try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        return directory
    }

    func saveLatestWindow(
        _ window: PoseWindow,
        label: PoseRecordingLabel,
        exerciseName: String,
        fps: Double
    ) throws -> URL {
        // These recordings are DEBUG training artifacts. They keep raw frames and the
        // normalized model view together so later training can audit preprocessing.
        guard let first = window.frames.first, let last = window.frames.last else {
            throw NSError(
                domain: "PoseRecordingService",
                code: 1,
                userInfo: [NSLocalizedDescriptionKey: "Window is empty."]
            )
        }

        let jointOrder = PoseWindow.modelJointOrder.map { Self.jointNameString($0) }
        let normalized = window.normalizedFeatureVector(jointOrder: PoseWindow.modelJointOrder)

        let rawFrames = window.frames.map { frame in
            let encodedJoints = frame.joints.reduce(into: [String: PoseJointRecord]()) { partial, item in
                let joint = item.key
                let sample = item.value
                partial[Self.jointNameString(joint)] = PoseJointRecord(
                    x: Double(sample.x),
                    y: Double(sample.y),
                    confidence: sample.confidence
                )
            }
            return PoseFrameRecord(timestamp: frame.timestamp, joints: encodedJoints)
        }

        let payload = PoseWindowRecording(
            exerciseName: exerciseName,
            label: label.rawValue,
            timestampStart: first.timestamp,
            timestampEnd: last.timestamp,
            fps: fps,
            jointOrder: jointOrder,
            normalizedKeypoints: normalized,
            rawKeypoints: rawFrames
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(payload)

        let stamp = Self.fileSafeTimestamp(Date())
        let fileName = "armraise_\(label.rawValue)_\(stamp).json"
        let fileURL = recordingsDirectory.appendingPathComponent(fileName)
        try data.write(to: fileURL, options: Data.WritingOptions.atomic)

        return fileURL
    }

    func allRecordingFiles() -> [URL] {
        let files = (try? fileManager.contentsOfDirectory(
            at: recordingsDirectory,
            includingPropertiesForKeys: [.creationDateKey],
            options: [.skipsHiddenFiles]
        )) ?? []

        return files
            .filter { $0.pathExtension.lowercased() == "json" }
            .sorted { lhs, rhs in
                let lDate = (try? lhs.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
                let rDate = (try? rhs.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
                return lDate > rDate
            }
    }

    private static func fileSafeTimestamp(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
            .replacingOccurrences(of: ":", with: "-")
    }

    private static func jointNameString(_ joint: VNHumanBodyPoseObservation.JointName) -> String {
        String(describing: joint.rawValue)
    }
}
#endif
