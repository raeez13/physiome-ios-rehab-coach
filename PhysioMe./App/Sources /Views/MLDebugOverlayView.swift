#if DEBUG
//
//  MLDebugOverlayView.swift
//  PhysioMe.
//

import Foundation
import SwiftUI

struct MLDebugOverlayView: View {
    let label: String
    let confidence: Float
    let source: String
    let forceStruggle: Bool
    let forceUnsafe: Bool
    let lastInferenceAgeSeconds: TimeInterval?
    let inferenceTickCount: Int
    let riskLine: String
    let gateLine: String
    let trackingLine: String
    let exerciseLine: String
    let sustainText: String
    let statusText: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(String(format: "Label %@  conf %.2f", label, confidence))
                .font(.caption2.monospaced())
                .foregroundStyle(.white)

            Text("Source \(source)")
                .font(.caption2.monospaced())
                .foregroundStyle(.white.opacity(0.92))

            Text("forceS \(forceStruggle ? "ON" : "OFF")  forceU \(forceUnsafe ? "ON" : "OFF")")
                .font(.caption2.monospaced())
                .foregroundStyle(.white.opacity(0.92))

            Text(
                String(
                    format: "age %@s  ticks %d",
                    lastInferenceAgeSeconds.map { String(format: "%.1f", $0) } ?? "--",
                    inferenceTickCount
                )
            )
                .font(.caption2.monospaced())
                .foregroundStyle(.white)

            if !riskLine.isEmpty {
                Text(riskLine)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.white.opacity(0.92))
            }

            if !gateLine.isEmpty {
                Text(gateLine)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.white.opacity(0.92))
            }

            if !trackingLine.isEmpty {
                Text(trackingLine)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.white.opacity(0.92))
            }

            if !exerciseLine.isEmpty {
                Text(exerciseLine)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.white.opacity(0.92))
            }

            if !sustainText.isEmpty {
                Text(sustainText)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.white.opacity(0.92))
            }

            if !statusText.isEmpty {
                Text(statusText)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.yellow.opacity(0.95))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color.black.opacity(0.68), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(0.2), lineWidth: 1)
        )
    }
}
#endif
