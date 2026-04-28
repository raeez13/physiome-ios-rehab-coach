//
//  PauseSafetyOverlayView.swift
//  PhysioMe.
//

import SwiftUI

struct PauseSafetyOverlayView: View {
    let state: SafetyPauseState
    let onPrimaryAction: () -> Void
    let onTryAgain: () -> Void
    let onEndExercise: () -> Void
    let onPainReport: (SafetyPainReport) -> Void

    @State private var showPainPicker = false

    private var reasonMessage: String {
        if !state.reasonText.isEmpty {
            return state.reasonText
        }
        switch state.label {
        case .unsafe:
            return "Your movement looks unstable right now."
        case .struggle:
            return "You seem to be struggling to complete the movement."
        case .ok:
            return "Let's pause and reset your movement safely."
        }
    }

    private var primaryTitle: String {
        // The primary action deliberately starts as rest before resume. Safety pauses
        // should slow the flow down enough for tracking and the user to settle.
        if !state.hasStartedRestCountdown {
            return "Rest 20s"
        }
        if state.restSecondsRemaining > 0 {
            return "Resting \(state.restSecondsRemaining)s"
        }
        if state.canResume {
            return "Resume"
        }
        return "Checking stability..."
    }

    private var isPrimaryDisabled: Bool {
        state.hasStartedRestCountdown && state.restSecondsRemaining > 0
    }

    var body: some View {
        VStack {
            Spacer()
            VStack(alignment: .leading, spacing: 14) {
                Text("Paused for safety")
                    .font(.title3.weight(.semibold))

                Text(reasonMessage)
                    .font(.body)
                    .foregroundStyle(.secondary)

                if state.hasStartedRestCountdown && !state.canResume && state.restSecondsRemaining <= 0 {
                    Text("Hold steady in frame. Resume unlocks after stable tracking.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Button(primaryTitle) {
                    onPrimaryAction()
                }
                .buttonStyle(.borderedProminent)
                .disabled(isPrimaryDisabled)

                HStack(spacing: 10) {
                    Button("Try again") {
                        onTryAgain()
                    }
                    .buttonStyle(.bordered)

                    Button("End exercise", role: .destructive) {
                        onEndExercise()
                    }
                    .buttonStyle(.bordered)
                }

                Button("I'm in pain") {
                    showPainPicker = true
                }
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
            }
            .padding(18)
            .frame(maxWidth: 520)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(Color.white.opacity(0.45), lineWidth: 1)
            )
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.38).ignoresSafeArea())
        .confirmationDialog("Pain level", isPresented: $showPainPicker, titleVisibility: .visible) {
            Button("Mild") { onPainReport(.mild) }
            Button("Moderate") { onPainReport(.moderate) }
            Button("Severe") { onPainReport(.severe) }
            Button("Cancel", role: .cancel) {}
        }
    }
}
