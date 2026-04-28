import SwiftUI

// Prototype manual controls for PoseViewModel. The production exercise flow uses
// ExerciseSessionView, but this remains useful for isolated tracking checks.
struct ControlPanel: View {
    @ObservedObject var vm: PoseViewModel

    var body: some View {
        VStack(spacing: 16) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("PhysioMe")
                        .font(.title2).fontWeight(.semibold)
                    Text(vm.exercise.displayName)
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Toggle(isOn: $vm.voiceOn) {
                    Image(systemName: vm.voiceOn ? "speaker.wave.2.fill" : "speaker.slash.fill")
                }
                .toggleStyle(.button)
                .tint(.blue)
            }

            // Exercise picker
            Picker("Exercise", selection: Binding(
                get: { vm.exercise },
                set: { vm.setExercise($0) }
            )) {
                ForEach(Exercise.allCases, id: \.self) { ex in
                    Text(ex.displayName).tag(ex)
                }
            }
            .pickerStyle(.segmented)

            // Hint / feedback
            Text(vm.hint)
                .font(.callout)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 10))

            // Angle progress
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Angle").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Text("\(Int(vm.displayAngle))°")
                        .font(.headline)
                }
                ProgressView(value: vm.angleProgress)
                    .tint(.blue)
            }

            // Stats
            VStack(spacing: 8) {
                StatRow(label: "Reps", value: "\(vm.reps)/\(vm.targetReps)")
                StatRow(label: "Last rep score", value: vm.lastRepScore == 0 ? "-" : "\(vm.lastRepScore)/100")
                StatRow(label: "Session time", value: vm.sessionTimeString)
            }
            .padding(.vertical, 4)

            Spacer()

            // Session controls
            HStack(spacing: 12) {
                Button(vm.isSessionActive ? "Pause" : "Start") {
                    if vm.isSessionActive {
                        vm.stopSession()
                    } else {
                        vm.startSession()
                    }
                }
                .buttonStyle(.borderedProminent)

                Button("Reset") {
                    vm.resetSession()
                }
                .buttonStyle(.bordered)
            }
        }
        .padding()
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
