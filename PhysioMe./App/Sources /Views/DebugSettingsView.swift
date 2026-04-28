#if DEBUG
//
//  DebugSettingsView.swift
//  PhysioMe.
//

import SwiftUI
import UIKit

struct DebugSettingsView: View {
    @ObservedObject var poseVM: PoseViewModel
    @Environment(\.dismiss) private var dismiss

    @AppStorage("debugShowMLOverlay") private var debugShowMLOverlay = false
    @AppStorage("forceStruggle") private var forceStruggle = false
    @AppStorage("forceUnsafe") private var forceUnsafe = false
    @AppStorage("debugMovementGateMinConfidence") private var movementGateMinConfidence = 0.6
    @AppStorage("debugMovementGateStableSeconds") private var movementGateStableSeconds = 0.8
    @AppStorage("debugPainCheckCooldownSeconds") private var painCheckCooldownSeconds = 90.0
    @AppStorage("debugRunStartupSelfTests") private var runStartupSelfTests = false

    @State private var statusMessage: String = ""
    @State private var showShareSheet = false
    @State private var shareItems: [Any] = []

    private var forcingModeText: String {
        if forceUnsafe {
            return "UNSAFE"
        }
        if forceStruggle {
            return "STRUGGLE"
        }
        return "OFF"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("ML Debug Flags") {
                    Text("FORCING: \(forcingModeText)")
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(forceUnsafe || forceStruggle ? Color.red : Color.secondary)

                    Toggle("Show ML overlay", isOn: $debugShowMLOverlay)

                    Toggle("Force STRUGGLE", isOn: Binding(
                        get: { forceStruggle },
                        set: { enabled in
                            forceStruggle = enabled
                            if enabled {
                                forceUnsafe = false
                            }
                        }
                    ))

                    Toggle("Force UNSAFE", isOn: Binding(
                        get: { forceUnsafe },
                        set: { enabled in
                            forceUnsafe = enabled
                            if enabled {
                                forceStruggle = false
                            }
                        }
                    ))

                    Button("Hard reset UserDefaults") {
                        forceStruggle = false
                        forceUnsafe = false
                        poseVM.syncDebugFlagsFromDefaults()
                        statusMessage = "forceUnsafe + forceStruggle set to false."
                    }
                }

                Section("Movement Risk Gate (Debug)") {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Min confidence: \(movementGateMinConfidence, specifier: "%.2f")")
                            .font(.footnote.weight(.semibold))
                        Slider(value: $movementGateMinConfidence, in: 0.2...0.8, step: 0.01)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Stable seconds: \(movementGateStableSeconds, specifier: "%.2f")s")
                            .font(.footnote.weight(.semibold))
                        Slider(value: $movementGateStableSeconds, in: 0.0...1.5, step: 0.05)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Pain cooldown: \(painCheckCooldownSeconds, specifier: "%.0f")s")
                            .font(.footnote.weight(.semibold))
                        Slider(value: $painCheckCooldownSeconds, in: 0...180, step: 5)
                    }
                }

                Section("Risk Injection") {
                    // Risk injection proves the pause/pain/logging plumbing works. It is
                    // not evidence that the trained model detects these states unaided.
                    Button("Inject LOW movement warning") {
                        poseVM.debugInjectMovementWarning(severity: .low)
                        statusMessage = "Injected LOW movement warning."
                    }

                    Button("Inject MED movement warning") {
                        poseVM.debugInjectMovementWarning(severity: .medium)
                        statusMessage = "Injected MED movement warning."
                    }

                    Button("Inject HIGH movement warning") {
                        poseVM.debugInjectMovementWarning(severity: .high)
                        statusMessage = "Injected HIGH movement warning."
                    }
                }

                Section("Model") {
                    Text(poseVM.debugModelDescription())
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                }

                Section("Diagnostics") {
                    Toggle("Run pose self-tests on next startup", isOn: $runStartupSelfTests)

                    Button("Run pose self-tests now") {
                        let passed = poseVM.debugRunPoseSafetySelfTests()
                        statusMessage = passed
                            ? "Pose self-tests passed."
                            : "Pose self-tests completed with failures. Check Xcode logs."
                    }
                }

                Section("Training Data Capture") {
                    Button("Record OK Window") {
                        captureWindow(label: .ok)
                    }
                    Button("Record STRUGGLE Window") {
                        captureWindow(label: .struggle)
                    }
                    Button("Record UNSAFE Window") {
                        captureWindow(label: .unsafe)
                    }

                    Button("Share recordings") {
                        let files = poseVM.debugRecordingFiles()
                        guard !files.isEmpty else {
                            statusMessage = "No recordings yet."
                            return
                        }
                        shareItems = files
                        showShareSheet = true
                    }
                }

                if !statusMessage.isEmpty {
                    Section("Status") {
                        Text(statusMessage)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Debug Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
        .sheet(isPresented: $showShareSheet) {
            DebugActivityViewController(items: shareItems)
        }
        .onAppear {
            poseVM.syncDebugFlagsFromDefaults()
        }
        .onChange(of: debugShowMLOverlay) { _, _ in
            poseVM.syncDebugFlagsFromDefaults()
        }
        .onChange(of: forceStruggle) { _, _ in
            poseVM.syncDebugFlagsFromDefaults()
        }
        .onChange(of: forceUnsafe) { _, _ in
            poseVM.syncDebugFlagsFromDefaults()
        }
    }

    private func captureWindow(label: PoseRecordingLabel) {
        if let url = poseVM.debugRecordLatestWindow(label: label) {
            statusMessage = "Saved \(url.lastPathComponent)"
        } else {
            statusMessage = "No complete window available yet."
        }
    }
}

private struct DebugActivityViewController: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
#endif
