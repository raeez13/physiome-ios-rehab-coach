//
//  ControlPanel.swift
//  PhysioMe.
//
//  Created by Raeez Jaldin on 11/11/2025.
//

import SwiftUI

struct ControlPanel: View {
    @ObservedObject var vm: PoseViewModel
    @State private var selectedExercise: Exercise = .shoulderRaise

    var body: some View {
        VStack(spacing: 16) {
            // Header
            VStack(spacing: 2) {
                Text("Session").font(.headline)
                Text(vm.isSessionActive ? "Live" : "Idle")
                    .font(.caption)
                    .foregroundStyle(vm.isSessionActive ? .green : .secondary)
            }
            .padding(.top, 18)

            // Stats
            VStack(alignment: .leading, spacing: 10) {
                StatRow(label: "Reps", value: "\(vm.reps)")
                StatRow(label: "Target", value: "\(vm.targetReps)")
                StatRow(label: "Timer", value: vm.sessionTimeString)
                ProgressView(value: vm.angleProgress)
                    .progressViewStyle(.linear)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 16).fill(.regularMaterial))

            // Exercise picker
            VStack(alignment: .leading, spacing: 8) {
                Text("Exercise").font(.subheadline).foregroundStyle(.secondary)
                Picker("", selection: $selectedExercise) {
                    ForEach(Exercise.allCases, id: \.self) { ex in
                        Text(ex.displayName).tag(ex)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: selectedExercise) { ex in
                    vm.setExercise(ex)
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 16).fill(.regularMaterial))

            // Controls
            VStack(spacing: 10) {
                Button {
                    vm.isSessionActive ? vm.stopSession() : vm.startSession()
                } label: {
                    HStack {
                        Image(systemName: vm.isSessionActive ? "pause.circle.fill" : "play.circle.fill")
                        Text(vm.isSessionActive ? "Stop Session" : "Start Session").fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)

                Button {
                    vm.toggleVoice()
                } label: {
                    HStack {
                        Image(systemName: vm.voiceOn ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        Text(vm.voiceOn ? "Voice: On" : "Voice: Off")
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                }
                .buttonStyle(.bordered)

                Button {
                    vm.resetSession()
                } label: {
                    HStack {
                        Image(systemName: "arrow.counterclockwise")
                        Text("Reset")
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                }
                .buttonStyle(.bordered)
                .tint(.orange)
            }

            Spacer()
        }
        .padding(16)
    }
}

struct StatRow: View {
    let label: String
    let value: String
    var body: some View {
        HStack {
            Text(label).foregroundStyle(.secondary)
            Spacer()
            Text(value).fontWeight(.semibold)
        }
        .font(.callout)
    }
}
