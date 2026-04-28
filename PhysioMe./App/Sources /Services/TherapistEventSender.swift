//
//  TherapistEventSender.swift
//  PhysioMe.
//

import Foundation

struct AutoPauseSummaryMetrics: Codable {
    let repsCompleted: Int
    let romDropPercent: Double?
    let warningCounts: [String: Int]
}

struct TherapistAutoPauseEventPayload: Codable {
    let patientId: String?
    let sessionId: String
    let exerciseId: String
    let timestamp: Date
    let planVersion: String?
    let eventType: String
    let modelLabel: String
    let modelConfidence: Float
    let sustainedDurationMs: Int
    let summaryMetrics: AutoPauseSummaryMetrics
    let userPainReport: String?
}

final class TherapistEventSender {
    static let shared = TherapistEventSender()

    // Replace with your production endpoint (IN DEVELOPMENT).
    private let endpoint = URL(string: "https://example.com/api/therapist-events")
    private let queue = DispatchQueue(label: "therapist.auto.pause.sender")

    private init() {}

    func sendAutoPauseEvent(_ payload: TherapistAutoPauseEventPayload) {
        guard let endpoint else { return }

        // Network delivery is best-effort in this prototype. The local session log is
        // still the durable record if the placeholder endpoint is still offline.
        queue.async {
            var request = URLRequest(url: endpoint)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")

            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            do {
                request.httpBody = try encoder.encode(payload)
            } catch {
                print("TherapistEventSender encode failed: \(error)")
                return
            }

            URLSession.shared.dataTask(with: request) { _, response, error in
                if let error {
                    print("TherapistEventSender network error: \(error)")
                    return
                }
                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    print("TherapistEventSender server status: \(http.statusCode)")
                }
            }.resume()
        }
    }
}
