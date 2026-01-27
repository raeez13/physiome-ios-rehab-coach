//
//  ExerciseSessionView.swift
//  PhysioMe.
//
//  Created by Raeez Jaldin on 02/12/2025.
//

import SwiftUI
import AVFoundation
import Vision

// Simple step model for the sequence on the right
struct ExerciseStep: Identifiable {
    let id = UUID()
    let title: String
    let detail: String
}

// Main session screen
struct ExerciseSessionView: View {
    let exercise: HomeExercise

    @StateObject private var poseVM = PoseViewModel()

    @State private var currentSet: Int = 1

    // Sequence – roughly matches your Figma steps
    private var steps: [ExerciseStep] {
        [
            ExerciseStep(
                title: "Stand relaxed with feet shoulder-width apart",
                detail: "Keep your posture neutral and shoulders relaxed."
            ),
            ExerciseStep(
                title: "Slowly raise your arm forward to shoulder height",
                detail: "Move in a smooth, controlled motion."
            ),
            ExerciseStep(
                title: "Hold your arm steady at shoulder height",
                detail: "Focus on keeping the arm level and steady."
            ),
            ExerciseStep(
                title: "Gently return your arm back down",
                detail: "Control the movement, avoid dropping the arm."
            )
        ]
    }

    private var setsGoal: Int { max(1, exercise.sets) }
    private var repsGoal: Int { max(1, exercise.reps) }

    // Map movement phase -> step index (0–3)
    private var currentStepIndex: Int {
        switch poseVM.movementPhase {
        case .start:    return 0
        case .raising:  return 1
        case .holding:  return 2
        case .lowering: return 3
        }
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.96, green: 0.99, blue: 0.98),
                    Color(red: 0.94, green: 0.98, blue: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 20) {

                header

                HStack(alignment: .top, spacing: 24) {
                    referenceColumn
                    guidanceColumn
                }

                fullSequenceSection

                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
        }
        .navigationBarBackButtonHidden(false)
        .onAppear {
            // Map exercise category to poseVM exercise
            if exercise.category.lowercased().contains("shoulder") {
                poseVM.setExercise(.shoulderRaise)
            } else if exercise.category.lowercased().contains("heel") {
                poseVM.setExercise(.heelRaise)
            } else if exercise.category.lowercased().contains("sit") {
                poseVM.setExercise(.sitToStand)
            }

            poseVM.targetReps = repsGoal
            poseVM.startSession()
        }
        .onDisappear {
            poseVM.stopSession()
        }
        .onChange(of: poseVM.reps) { newValue in
            // Simple set progression: when reps for this set are done, move to next set
            if newValue >= repsGoal && currentSet < setsGoal {
                currentSet += 1
                poseVM.resetSession()
                poseVM.targetReps = repsGoal
                poseVM.startSession()
            }
        }
    }

    // MARK: - Header (top bar)

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text("IN PROGRESS")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                Text(exercise.name)
                    .font(.title3)
                    .fontWeight(.semibold)
            }

            Spacer()

            HStack(spacing: 16) {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Sets")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("\(currentSet)/\(setsGoal)")
                        .font(.headline)
                }

                VStack(alignment: .trailing, spacing: 2) {
                    Text("Reps")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("\(poseVM.reps)/\(repsGoal)")
                        .font(.headline)
                }
            }
        }
    }

    // MARK: - Left: reference pose + camera

    private var referenceColumn: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("REFERENCE POSE")
                .font(.caption)
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            ZStack(alignment: .bottomTrailing) {
                RoundedRectangle(cornerRadius: 32, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.94, green: 0.97, blue: 1.0),
                                Color(red: 0.90, green: 0.98, blue: 0.96)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .shadow(color: .black.opacity(0.06), radius: 20, x: 0, y: 12)

                // Reference “coach” – later swap for video/animation
                ReferenceStickFigureView()
                    .padding(.horizontal, 32)
                    .padding(.vertical, 24)

                // Camera thumbnail with skeletal tracking
                CameraThumbnailView(vm: poseVM)
                    .padding(20)
            }
            .frame(minHeight: 280)

            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Set Progress")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ProgressView(value: Double(poseVM.reps),
                                 total: Double(repsGoal))
                        .tint(Color.purple)
                }
                Spacer()
                Text("\(poseVM.reps)/\(repsGoal)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4)
        }
    }

    // MARK: - Right: guidance + current movement

    private var guidanceColumn: some View {
        VStack(alignment: .leading, spacing: 16) {

            VStack(alignment: .leading, spacing: 8) {
                Text("VOICE GUIDANCE")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .fill(Color.white.opacity(0.9))
                            .frame(width: 32, height: 32)
                        Image(systemName: "speaker.wave.2.fill")
                            .foregroundStyle(Color.green)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Guidance")
                            .font(.subheadline)
                            .fontWeight(.medium)
                        Text("Breathe with each movement")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.95, green: 0.98, blue: 1.0),
                                    Color(red: 0.96, green: 0.97, blue: 1.0)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                )
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("CURRENT MOVEMENT")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        // You can make this text depend on phase later if you want
                        Text("Hold Position")
                            .font(.subheadline)
                            .fontWeight(.medium)
                        Text("2 seconds")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Text(poseVM.hint)
                            .font(.footnote)
                            .foregroundStyle(.primary)
                            .padding(.top, 4)
                    }
                    Spacer()
                    ZStack {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.white.opacity(0.9))
                        Text("\(currentStepIndex + 1)/\(steps.count)")
                            .font(.footnote)
                            .fontWeight(.medium)
                            .foregroundStyle(.secondary)
                    }
                    .frame(width: 44, height: 32)
                }
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.93, green: 0.97, blue: 1.0),
                                    Color(red: 0.90, green: 0.98, blue: 1.0)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                )
            }
        }
        .frame(maxWidth: 360)
    }

    // MARK: - Bottom: full sequence

    private var fullSequenceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("FULL SEQUENCE")
                .font(.caption)
                .foregroundStyle(.secondary)
                .textCase(.uppercase)

            VStack(spacing: 8) {
                ForEach(Array(steps.enumerated()), id: \.1.id) { index, step in
                    HStack(alignment: .top, spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(index <= currentStepIndex
                                      ? Color.green.opacity(0.15)
                                      : Color.white)
                                .frame(width: 26, height: 26)
                            Image(systemName: index <= currentStepIndex
                                  ? "checkmark"
                                  : "circle")
                                .font(.caption)
                                .foregroundStyle(
                                    index <= currentStepIndex
                                    ? Color.green
                                    : Color.gray.opacity(0.5)
                                )
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text(step.title)
                                .font(.subheadline)
                                .fontWeight(.medium)
                            Text(step.detail)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(index == currentStepIndex
                                  ? Color(red: 0.92, green: 0.98, blue: 0.96)
                                  : Color.white.opacity(0.9))
                    )
                }
            }
        }
    }
}

// MARK: - Reference figure placeholder

struct ReferenceStickFigureView: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let centerX = w * 0.35
            let centerY = h * 0.4

            ZStack {
                // torso
                Path { path in
                    path.move(to: CGPoint(x: centerX, y: centerY))
                    path.addLine(to: CGPoint(x: centerX, y: centerY + 120))
                }
                .stroke(Color.purple, lineWidth: 4)

                // arm (reference bar)
                Path { path in
                    path.move(to: CGPoint(x: centerX, y: centerY + 10))
                    path.addLine(to: CGPoint(x: centerX + 120, y: centerY + 10))
                }
                .stroke(Color.green, lineWidth: 6)

                // other arm
                Path { path in
                    path.move(to: CGPoint(x: centerX, y: centerY + 10))
                    path.addLine(to: CGPoint(x: centerX - 90, y: centerY + 90))
                }
                .stroke(Color.purple, lineWidth: 4)

                // legs
                Path { path in
                    path.move(to: CGPoint(x: centerX, y: centerY + 120))
                    path.addLine(to: CGPoint(x: centerX - 60, y: centerY + 200))
                    path.move(to: CGPoint(x: centerX, y: centerY + 120))
                    path.addLine(to: CGPoint(x: centerX + 60, y: centerY + 200))
                }
                .stroke(Color.purple, lineWidth: 4)

                // head
                Circle()
                    .stroke(Color.purple, lineWidth: 4)
                    .frame(width: 50, height: 50)
                    .position(x: centerX, y: centerY - 40)
            }
        }
    }
}

// MARK: - Camera thumbnail using existing pipeline

struct CameraThumbnailView: View {
    @ObservedObject var vm: PoseViewModel

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color.black)

            GeometryReader { _ in
                ZStack {
                    CameraView { buffer, dims in
                        vm.handleSampleBuffer(buffer, dims)
                    }
                    SkeletonOverlay(points: vm.currentPoints, size: vm.previewSize)
                }
            }

            Text("Your View")
                .font(.caption2)
                .fontWeight(.medium)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.8), in: Capsule())
                .padding(8)
        }
        .frame(width: 160, height: 190)
        .shadow(color: .black.opacity(0.5), radius: 12, x: 0, y: 8)
    }
}
