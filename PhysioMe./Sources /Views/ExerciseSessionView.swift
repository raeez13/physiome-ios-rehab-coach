//
//  ExerciseSessionView.swift
//  PhysioMe.
//
//  Created by Raeez Jaldin on 02/12/2025.
//

import SwiftUI
import AVFoundation
import Vision

private enum SessionPhase {
    case alignment
    case transition
    case exercise
    case completed
}

private enum AlignmentState {
    case positioning
    case confirmed
}

private enum FeedbackType {
    case encouragement
    case guidance
    case rest
}

private struct SessionFeedback {
    let message: String
    let type: FeedbackType
}

private struct SessionStep: Identifiable {
    let id: Int
    let instruction: String
    let focusArea: String
    let duration: String
}

struct ExerciseSessionView: View {
    let exercise: HomeExercise

    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @StateObject private var poseVM = PoseViewModel()

    @State private var sessionPhase: SessionPhase = .alignment
    @State private var alignmentState: AlignmentState = .positioning

    @State private var isVoiceEnabled = true
    @State private var isTracking = false

    @State private var currentSet = 1
    @State private var alignmentProgress: Double = 0
    @State private var autoStartCountdown = 5
    @State private var transitionCountdown = 3
    @State private var poseAccuracy = 0
    @State private var feedbackTick = 0
    @State private var sessionStartTime = Date()
#if DEBUG
    @State private var showDebugSettings = false
#endif

    @State private var feedback = SessionFeedback(
        message: "Step into view and position yourself in the frame.",
        type: .guidance
    )

    private let alignmentTicker = Timer.publish(every: 0.45, on: .main, in: .common).autoconnect()
    private let secondTicker = Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()

    private let steps: [SessionStep] = [
        SessionStep(
            id: 1,
            instruction: "Stand relaxed with your feet shoulder-width apart.",
            focusArea: "Starting Position",
            duration: "Hold for 2 seconds"
        ),
        SessionStep(
            id: 2,
            instruction: "Slowly raise your arm forward to shoulder height.",
            focusArea: "Upward Movement",
            duration: "3 seconds"
        ),
        SessionStep(
            id: 3,
            instruction: "Hold your arm steady at shoulder height.",
            focusArea: "Hold Position",
            duration: "2 seconds"
        ),
        SessionStep(
            id: 4,
            instruction: "Gently lower your arm back to the starting position.",
            focusArea: "Downward Movement",
            duration: "3 seconds"
        )
    ]

    private let alignmentJoints: [VNHumanBodyPoseObservation.JointName] = [
        .neck,
        .root,
        .leftShoulder,
        .rightShoulder,
        .leftHip,
        .rightHip
    ]

    private var setsGoal: Int { max(1, exercise.sets) }
    private var repsGoal: Int { max(1, exercise.reps) }

    private var currentStepIndex: Int {
        switch poseVM.movementPhase {
        case .start: return 0
        case .raising: return 1
        case .holding: return 2
        case .lowering: return 3
        }
    }

    private var safeStepIndex: Int {
        min(max(currentStepIndex, 0), steps.count - 1)
    }

    private var elapsedSeconds: Int {
        Int(Date().timeIntervalSince(sessionStartTime))
    }

    private var useSideBySideLayout: Bool {
        horizontalSizeClass == .regular
    }

    var body: some View {
        ZStack {
            switch sessionPhase {
            case .alignment:
                alignmentPhaseView
            case .transition:
                transitionPhaseView
            case .exercise:
                exercisePhaseView
            case .completed:
                completionView
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear(perform: configureSession)
        .onDisappear {
            poseVM.stopSession()
        }
        .onReceive(alignmentTicker) { _ in
            handleAlignmentTick()
        }
        .onReceive(secondTicker) { _ in
            handleSecondTick()
        }
        .onChange(of: poseVM.reps) { _, newValue in
            handleRepChange(newValue)
        }
        .onChange(of: poseVM.lastRepScore) { _, score in
            if score > 0 {
                poseAccuracy = score
            }
        }
        .onChange(of: poseVM.isSessionActive) { _, active in
            guard sessionPhase == .exercise else { return }
            if !active && isTracking {
                isTracking = false
                if poseVM.trackingIssueType != .ok {
                    feedback = SessionFeedback(
                        message: poseVM.trackingGuidanceBody,
                        type: .rest
                    )
                } else {
                    feedback = SessionFeedback(
                        message: "Tracking paused. Resume when ready.",
                        type: .rest
                    )
                }
            }
        }
        .onChange(of: poseVM.safetyPauseState) { _, state in
            guard sessionPhase == .exercise else { return }
            if state != nil {
                isTracking = false
                feedback = SessionFeedback(
                    message: "Paused for safety. Follow the on-screen options to continue.",
                    type: .rest
                )
            }
        }
        .sheet(
            item: Binding(
                get: { poseVM.pendingPainCheck },
                set: { value in
                    if value == nil {
                        poseVM.clearPainCheckPrompt()
                    }
                }
            )
        ) { prompt in
            painCheckSheet(prompt)
        }
#if DEBUG
        .sheet(isPresented: $showDebugSettings) {
            DebugSettingsView(poseVM: poseVM)
        }
#endif
    }

    // MARK: - Alignment

    private var alignmentPhaseView: some View {
        GeometryReader { geo in
            let contentWidth = min(max(geo.size.width - 36, 320), 760)

            ZStack {
                LinearGradient(
                    colors: [
                        Color(red: 0.10, green: 0.10, blue: 0.18),
                        Color(red: 0.09, green: 0.13, blue: 0.24)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()

                VStack(spacing: 18) {
                    HStack {
                        sessionIconButton(systemName: "xmark") {
                            dismiss()
                        }

                        Spacer()

                        sessionIconButton(systemName: isVoiceEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill") {
                            setVoiceEnabled(!isVoiceEnabled)
                        }
                    }

                    VStack(spacing: 6) {
                        Text("PREPARING EXERCISE")
                            .font(.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(.white.opacity(0.65))

                        Text(exercise.name)
                            .font(.title3)
                            .fontWeight(.semibold)
                            .foregroundStyle(.white)

                        Text("\(setsGoal) sets x \(repsGoal) reps")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.75))
                    }

                    guidanceBubble
                        .frame(width: contentWidth)

                    alignmentCapturePanel
                        .frame(width: contentWidth)

                    if alignmentState == .confirmed {
                        autoStartView
                            .frame(width: contentWidth)
                    } else {
                        Button("Start Exercise Now") {
                            startTransition()
                        }
                        .buttonStyle(PrimaryActionStyle(colors: [Color.green, Color.mint]))
                        .frame(width: contentWidth)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.horizontal, 18)
                .padding(.vertical, 18)
            }
        }
    }

    private var guidanceBubble: some View {
        HStack(alignment: .center, spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color.white.opacity(0.2))
                    .frame(width: 44, height: 44)
                Image(systemName: "speaker.wave.2.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
            }

            Text(feedback.message)
                .font(.headline)
                .foregroundStyle(.white)
                .multilineTextAlignment(.leading)

            Spacer(minLength: 0)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.white.opacity(0.12))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.white.opacity(0.2), lineWidth: 1)
        )
        .frame(maxWidth: .infinity)
    }

    private var alignmentCapturePanel: some View {
        VStack(spacing: 14) {
            alignmentCameraFrame
                .frame(maxWidth: .infinity)
                .aspectRatio(3.0 / 4.0, contentMode: .fit)
                .frame(maxHeight: 560)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    alignmentTipPill(icon: "figure.stand", text: "Full body visible", highlighted: alignmentProgress >= 45)
                    alignmentTipPill(icon: "viewfinder", text: "Stay centered", highlighted: alignmentProgress >= 25)
                    alignmentTipPill(icon: "figure.walk.motion", text: "Step back if too close", highlighted: alignmentProgress >= 10)
                }
                .padding(.horizontal, 2)
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)

            alignmentProgressView
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color.white.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(Color.white.opacity(0.16), lineWidth: 1)
        )
    }

    private func alignmentTipPill(icon: String, text: String, highlighted: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.caption.weight(.semibold))
            Text(text)
                .font(.caption.weight(.medium))
        }
        .foregroundStyle(highlighted ? Color.white : Color.white.opacity(0.78))
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(
            Capsule()
                .fill(highlighted ? Color.white.opacity(0.22) : Color.white.opacity(0.10))
        )
        .overlay(
            Capsule()
                .stroke(Color.white.opacity(highlighted ? 0.32 : 0.18), lineWidth: 1)
        )
    }

    private var alignmentCameraStatusText: String {
        if alignmentState == .confirmed {
            return "Aligned. Hold steady."
        }
        if alignmentProgress < 35 {
            return "Step back so your full body fits in the guide."
        }
        if alignmentProgress < 75 {
            return "Good. Keep your body centered in the frame."
        }
        return "Almost ready. Hold still for auto-start."
    }

    private var alignmentCameraFrame: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(Color.black.opacity(0.65))

            ZStack {
                CameraView(sampleHandler: poseVM.handleSampleBuffer)
                SkeletonOverlay(points: poseVM.currentPoints, size: poseVM.previewSize)
            }
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))

            alignmentGuideOverlay

            if alignmentState == .confirmed {
                VStack {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 72))
                        .foregroundStyle(.green)
                        .shadow(color: Color.green.opacity(0.4), radius: 10, x: 0, y: 6)
                }
                .transition(.scale.combined(with: .opacity))
            }
        }
        .overlay {
            GeometryReader { geo in
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(
                        alignmentState == .confirmed ? Color.green.opacity(0.9) : Color.white.opacity(0.52),
                        style: StrokeStyle(lineWidth: 2, dash: [10, 8])
                    )
                    .frame(
                        width: geo.size.width * 0.72,
                        height: geo.size.height * 0.90
                    )
                    .position(
                        x: geo.size.width / 2,
                        y: geo.size.height / 2
                    )
            }
            .padding(10)
        }
        .overlay(alignment: .bottom) {
            Text(alignmentCameraStatusText)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.black.opacity(0.55), in: Capsule())
                .padding(.bottom, 12)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(alignmentState == .confirmed ? Color.green : Color(red: 0.42, green: 0.62, blue: 0.53), lineWidth: 4)
        )
        .animation(.easeInOut(duration: 0.35), value: alignmentState)
    }

    private var alignmentGuideOverlay: some View {
        GeometryReader { geo in
            ZStack {
                // Corner guides
                cornerGuide(size: geo.size, at: .topLeading)
                cornerGuide(size: geo.size, at: .topTrailing)
                cornerGuide(size: geo.size, at: .bottomLeading)
                cornerGuide(size: geo.size, at: .bottomTrailing)

                // Body outline guide
                Path { path in
                    let width = geo.size.width
                    let height = geo.size.height
                    path.addEllipse(in: CGRect(x: width * 0.42, y: height * 0.10, width: width * 0.16, height: width * 0.16))
                    path.move(to: CGPoint(x: width * 0.50, y: height * 0.24))
                    path.addLine(to: CGPoint(x: width * 0.50, y: height * 0.56))
                    path.move(to: CGPoint(x: width * 0.50, y: height * 0.30))
                    path.addLine(to: CGPoint(x: width * 0.34, y: height * 0.44))
                    path.move(to: CGPoint(x: width * 0.50, y: height * 0.30))
                    path.addLine(to: CGPoint(x: width * 0.66, y: height * 0.44))
                    path.move(to: CGPoint(x: width * 0.50, y: height * 0.56))
                    path.addLine(to: CGPoint(x: width * 0.42, y: height * 0.80))
                    path.move(to: CGPoint(x: width * 0.50, y: height * 0.56))
                    path.addLine(to: CGPoint(x: width * 0.58, y: height * 0.80))
                }
                .stroke(
                    Color.purple.opacity(0.75),
                    style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round, dash: [8, 8])
                )
            }
        }
        .padding(8)
    }

    private enum CornerPosition {
        case topLeading
        case topTrailing
        case bottomLeading
        case bottomTrailing
    }

    @ViewBuilder
    private func cornerGuide(size: CGSize, at position: CornerPosition) -> some View {
        let side: CGFloat = 56
        let strokeColor = alignmentState == .confirmed ? Color.green : Color(red: 0.42, green: 0.62, blue: 0.53)

        Path { path in
            switch position {
            case .topLeading:
                path.move(to: CGPoint(x: 0, y: side))
                path.addLine(to: CGPoint(x: 0, y: 0))
                path.addLine(to: CGPoint(x: side, y: 0))
            case .topTrailing:
                path.move(to: CGPoint(x: size.width - side, y: 0))
                path.addLine(to: CGPoint(x: size.width, y: 0))
                path.addLine(to: CGPoint(x: size.width, y: side))
            case .bottomLeading:
                path.move(to: CGPoint(x: 0, y: size.height - side))
                path.addLine(to: CGPoint(x: 0, y: size.height))
                path.addLine(to: CGPoint(x: side, y: size.height))
            case .bottomTrailing:
                path.move(to: CGPoint(x: size.width - side, y: size.height))
                path.addLine(to: CGPoint(x: size.width, y: size.height))
                path.addLine(to: CGPoint(x: size.width, y: size.height - side))
            }
        }
        .stroke(strokeColor, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
    }

    private var alignmentProgressView: some View {
        VStack(spacing: 8) {
            HStack {
                Text("ALIGNMENT PROGRESS")
                    .font(.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(.white.opacity(0.7))
                Spacer()
                Text("\(Int(alignmentProgress))%")
                    .font(.title3)
                    .foregroundStyle(.white)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.2))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.42, green: 0.62, blue: 0.53),
                                    Color.green
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: geo.size.width * CGFloat(alignmentProgress / 100))
                }
            }
            .frame(height: 14)

            Text(alignmentState == .confirmed ? "Perfect alignment." : "Position yourself within the frame.")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.75))
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.black.opacity(0.22))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
    }

    private var autoStartView: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .stroke(Color.white.opacity(0.25), lineWidth: 5)

                Circle()
                    .trim(from: 0, to: CGFloat(max(0, min(1, Double(5 - autoStartCountdown) / 5.0))))
                    .stroke(Color.green, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.3), value: autoStartCountdown)

                Text("\(max(autoStartCountdown, 0))")
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
            .frame(width: 120, height: 120)

            Text("Step back from your device...")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.8))
        }
    }

    // MARK: - Transition

    private var transitionPhaseView: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.10, green: 0.10, blue: 0.18),
                    Color(red: 0.09, green: 0.13, blue: 0.24)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            VStack(spacing: 24) {
                ReferenceStickFigureView(currentStepIndex: 1)
                    .frame(width: 260, height: 420)
                    .opacity(0.28)

                ZStack {
                    Circle()
                        .fill(Color.green.opacity(0.18))
                        .frame(width: 180, height: 180)
                    Circle()
                        .stroke(Color.green.opacity(0.5), lineWidth: 3)
                        .frame(width: 180, height: 180)

                    Text("\(transitionCountdown)")
                        .font(.system(size: 92, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                }

                Text("Get ready...")
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.85))
            }
            .padding(24)
        }
    }

    // MARK: - Exercise

    private var exerciseForegroundBackground: some View {
        LinearGradient(
            colors: [
                Color(red: 0.96, green: 0.98, blue: 0.97),
                Color(red: 0.92, green: 0.96, blue: 0.99)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
    }

    private var exercisePhaseView: some View {
        ZStack {
            exerciseForegroundBackground

            VStack(spacing: 0) {
                exerciseHeader

                ScrollView {
                    VStack(spacing: 22) {
                        if useSideBySideLayout {
                            HStack(alignment: .top, spacing: 24) {
                                referenceColumn
                                guidanceColumn
                            }
                        } else {
                            VStack(spacing: 18) {
                                referenceColumn
                                guidanceColumn
                            }
                        }

                        fullSequenceSection
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 18)
                    .padding(.bottom, 30)
                }

                exerciseFooter
            }

            if let state = poseVM.safetyPauseState {
                PauseSafetyOverlayView(
                    state: state,
                    onPrimaryAction: handleSafetyPrimaryActionFromView,
                    onTryAgain: handleSafetyTryAgainFromView,
                    onEndExercise: handleSafetyEndExerciseFromView,
                    onPainReport: { report in
                        poseVM.submitSafetyPainReport(report)
                    }
                )
                .transition(.opacity)
                .zIndex(20)
            }

#if DEBUG
            if poseVM.isMLDebugOverlayEnabled {
                VStack {
                    HStack {
                        Spacer()
                        MLDebugOverlayView(
                            label: poseVM.mlCurrentPrediction.label.rawValue,
                            confidence: poseVM.mlCurrentPrediction.confidence,
                            source: poseVM.mlCurrentPrediction.source == .model ? "model" : "rule",
                            forceStruggle: poseVM.mlDebugForceStruggleLive,
                            forceUnsafe: poseVM.mlDebugForceUnsafeLive,
                            lastInferenceAgeSeconds: poseVM.mlDebugLastInferenceAgeSeconds,
                            inferenceTickCount: poseVM.mlDebugInferenceTickCount,
                            riskLine: poseVM.mlDebugRiskLine,
                            gateLine: poseVM.mlDebugGateLine,
                            trackingLine: poseVM.mlDebugTrackingLine,
                            sustainText: poseVM.mlDebugSustainText,
                            statusText: poseVM.mlDebugInferenceStatusText
                        )
                    }
                    Spacer()
                }
                .padding(.top, 10)
                .padding(.trailing, 14)
                .allowsHitTesting(false)
                .zIndex(21)
            }
#endif
        }
    }

    private var exerciseHeader: some View {
        VStack(spacing: 14) {
            HStack {
                sessionIconButton(systemName: "xmark", lightStyle: true) {
                    dismiss()
                }

                Spacer()

                HStack(spacing: 10) {
                    HStack(spacing: 10) {
                        Circle()
                            .fill(Color(red: 0.42, green: 0.62, blue: 0.53))
                            .frame(width: 10, height: 10)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Alignment")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Text("\(max(0, poseAccuracy))%")
                                .font(.subheadline.weight(.medium))
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.white.opacity(0.85), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                    sessionIconButton(
                        systemName: isVoiceEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill",
                        lightStyle: true
                    ) {
                        setVoiceEnabled(!isVoiceEnabled)
                    }
                }
            }

            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("IN PROGRESS")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(exercise.name)
                        .font(.title3.weight(.semibold))
                }

                Spacer()

                HStack(spacing: 18) {
                    statColumn(title: "Sets", value: "\(currentSet)", total: "\(setsGoal)")
                    Divider().frame(height: 28)
                    statColumn(title: "Reps", value: "\(poseVM.reps)", total: "\(repsGoal)")
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .background(.ultraThinMaterial)
        .overlay(Rectangle().fill(Color.black.opacity(0.05)).frame(height: 1), alignment: .bottom)
#if DEBUG
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 2.0).onEnded { _ in
                showDebugSettings = true
            }
        )
#endif
    }

    private func statColumn(title: String, value: String, total: String) -> some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text("\(value)/\(total)")
                .font(.headline)
        }
    }

    private var referenceColumn: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("COACH VIDEO")
                .font(.caption2)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)

            VStack(spacing: 0) {
                ZStack(alignment: .topTrailing) {
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.92, green: 0.96, blue: 0.91),
                                    Color(red: 0.91, green: 0.95, blue: 0.99),
                                    Color(red: 0.95, green: 0.92, blue: 0.98)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )

                    ReferenceStickFigureView(currentStepIndex: safeStepIndex)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 22)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Current Step")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text("\(safeStepIndex + 1) of \(steps.count)")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.white.opacity(0.9), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Color.white.opacity(0.85), lineWidth: 1)
                    )
                    .padding(.top, 14)
                    .padding(.leading, 14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                    cameraPiPView
                        .padding(14)
                }
                .frame(height: 520)

                VStack(spacing: 8) {
                    HStack {
                        Text("Set Progress")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(poseVM.reps)/\(repsGoal)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.gray.opacity(0.15))

                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            Color(red: 0.42, green: 0.62, blue: 0.53),
                                            Color.purple
                                        ],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: geo.size.width * CGFloat(Double(poseVM.reps) / Double(repsGoal)))
                                .animation(.easeInOut(duration: 0.35), value: poseVM.reps)
                        }
                    }
                    .frame(height: 12)
                }
                .padding(14)
                .background(.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
            .background(.white.opacity(0.75), in: RoundedRectangle(cornerRadius: 32, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 32, style: .continuous)
                    .stroke(Color.black.opacity(0.05), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.07), radius: 18, x: 0, y: 10)
        }
    }

    private var cameraPiPView: some View {
        ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.black.opacity(0.9))

            ZStack {
                CameraView(sampleHandler: poseVM.handleSampleBuffer)
                SkeletonOverlay(points: poseVM.currentPoints, size: poseVM.previewSize)
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

            if poseVM.recenterOverlayVisible {
                VStack(spacing: 6) {
                    Image(systemName: "viewfinder")
                        .font(.title3.weight(.semibold))
                }
                .foregroundStyle(.white)
                .padding(10)
                .background(Color.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }

            Text("Your View")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.black.opacity(0.55), in: Capsule())
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(8)
        }
        .frame(width: 180, height: 220)
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.85), lineWidth: 2)
        )
        .shadow(color: .black.opacity(0.35), radius: 10, x: 0, y: 6)
    }

    private var guidanceColumn: some View {
        let showTrackingGuidance = sessionPhase == .exercise && poseVM.trackingIssueType != .ok
        let guidanceTitle = showTrackingGuidance ? poseVM.trackingGuidanceTitle : feedbackTypeTitle(feedback.type)
        let guidanceBody = showTrackingGuidance ? poseVM.trackingGuidanceBody : feedback.message
        let guidanceAction = showTrackingGuidance ? poseVM.trackingGuidanceActionLabel : nil
        let guidanceType: FeedbackType = showTrackingGuidance ? (poseVM.isSessionActive ? .guidance : .rest) : feedback.type

        return VStack(alignment: .leading, spacing: 14) {
            Text("VOICE GUIDANCE")
                .font(.caption2)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)

            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.white.opacity(0.9))
                        .frame(width: 44, height: 44)
                    Image(systemName: "speaker.wave.2.fill")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color(red: 0.42, green: 0.62, blue: 0.53))
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(guidanceTitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(guidanceBody)
                        .font(.title3)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let guidanceAction, !guidanceAction.isEmpty {
                        Text(guidanceAction)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }
            .padding(16)
            .background(
                feedbackBackground(guidanceType),
                in: RoundedRectangle(cornerRadius: 26, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .stroke(Color.white.opacity(0.75), lineWidth: 1)
            )
            .animation(.easeInOut(duration: 0.25), value: guidanceBody)

            Text("CURRENT MOVEMENT")
                .font(.caption2)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)

            let step = steps[safeStepIndex]
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(step.focusArea)
                            .font(.title3.weight(.semibold))
                        Text(step.duration)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("\(safeStepIndex + 1)/\(steps.count)")
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.white.opacity(0.9), in: Capsule())
                }

                Text(step.instruction)
                    .font(.title3)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(18)
            .background(
                LinearGradient(
                    colors: [Color(red: 0.92, green: 0.95, blue: 1.0), Color(red: 0.90, green: 0.96, blue: 1.0)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 28, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(Color.white.opacity(0.8), lineWidth: 1)
            )
            .animation(.easeInOut(duration: 0.25), value: safeStepIndex)
        }
        .frame(maxWidth: 420, alignment: .leading)
    }

    private var fullSequenceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("FULL SEQUENCE")
                .font(.caption2)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)
                .tracking(1.2)

            VStack(spacing: 12) {
                ForEach(steps) { step in
                    let index = step.id - 1
                    let isCurrent = index == safeStepIndex
                    let isDone = index < safeStepIndex

                    fullSequenceRow(
                        step: step,
                        isCurrent: isCurrent,
                        isDone: isDone
                    )
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color.white.opacity(0.40))
            )
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(Color(red: 0.93, green: 0.94, blue: 0.95).opacity(0.96))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(Color.white.opacity(0.72), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.08), radius: 16, x: 0, y: 10)
    }

    private func fullSequenceRow(step: SessionStep, isCurrent: Bool, isDone: Bool) -> some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(0.9))
                    .frame(width: 40, height: 40)

                if isDone {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(Color(red: 0.50, green: 0.69, blue: 0.62))
                } else {
                    Text("\(step.id)")
                        .font(.title3.weight(.medium))
                        .foregroundStyle(isCurrent ? Color(red: 0.27, green: 0.50, blue: 0.39) : Color(red: 0.74, green: 0.77, blue: 0.81))
                }
            }

            Text(step.instruction)
                .font(.title3)
                .foregroundStyle(isCurrent ? Color(red: 0.17, green: 0.23, blue: 0.30) : isDone ? Color(red: 0.47, green: 0.52, blue: 0.58) : Color(red: 0.55, green: 0.59, blue: 0.64))
                .lineLimit(1)

            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(
                    isCurrent
                    ? Color(red: 0.84, green: 0.90, blue: 0.85)
                    : isDone
                    ? Color(red: 0.86, green: 0.92, blue: 0.90)
                    : Color.white.opacity(0.45)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(
                    isCurrent ? Color(red: 0.63, green: 0.75, blue: 0.66) : Color.clear,
                    lineWidth: 1
                )
        )
        .opacity(isDone ? 0.95 : isCurrent ? 1 : 0.78)
    }

    private var exerciseFooter: some View {
        VStack(spacing: 10) {
            if isTracking {
                Button {
                    handlePause()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "pause.fill")
                        Text("Pause and Rest")
                    }
                }
                .buttonStyle(SecondaryActionStyle())
            }

            if !isTracking && poseVM.reps < repsGoal {
                Button {
                    handleResume()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "play.fill")
                        Text("Continue Practice")
                    }
                }
                .buttonStyle(PrimaryActionStyle(colors: [Color(red: 0.42, green: 0.62, blue: 0.53), Color(red: 0.54, green: 0.69, blue: 0.59)]))
            }

            if !isTracking && poseVM.reps >= repsGoal {
                Button {
                    handleNextSetOrComplete()
                } label: {
                    Text(currentSet < setsGoal ? "Begin Next Set" : "Complete Session")
                }
                .buttonStyle(PrimaryActionStyle(colors: [Color.purple, Color(red: 0.65, green: 0.56, blue: 0.95)]))
            }

            Text("Listen to your body. Rest whenever you need.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 16)
        .background(.ultraThinMaterial)
        .overlay(Rectangle().fill(Color.black.opacity(0.05)).frame(height: 1), alignment: .top)
    }

    @ViewBuilder
    private func painCheckSheet(_ prompt: PainCheckPrompt) -> some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("Pain Check")
                    .font(.title2.weight(.semibold))

                Text(prompt.reason)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(spacing: 10) {
                    Button("No Pain") {
                        poseVM.submitPainCheck(level: .none)
                    }
                    .buttonStyle(SecondaryActionStyle())

                    Button("Mild Pain") {
                        poseVM.submitPainCheck(level: .mild)
                    }
                    .buttonStyle(SecondaryActionStyle())

                    Button("Moderate Pain") {
                        poseVM.submitPainCheck(level: .moderate)
                    }
                    .buttonStyle(PrimaryActionStyle(colors: [Color.orange, Color(red: 0.96, green: 0.58, blue: 0.25)]))

                    Button("Severe Pain") {
                        poseVM.submitPainCheck(level: .severe)
                    }
                    .buttonStyle(PrimaryActionStyle(colors: [Color.red, Color(red: 0.78, green: 0.12, blue: 0.12)]))
                }

                Spacer()
            }
            .padding(20)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Later") {
                        poseVM.clearPainCheckPrompt()
                    }
                }
            }
        }
    }

    // MARK: - Completion

    private var completionView: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.96, green: 0.98, blue: 0.97),
                    Color(red: 0.92, green: 0.96, blue: 0.99)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 20) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 84))
                    .foregroundStyle(Color.green)

                Text("Session Complete")
                    .font(.largeTitle.weight(.bold))

                Text("Great work. Your exercise session has been completed.")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)

                VStack(spacing: 10) {
                    summaryRow(title: "Exercise", value: exercise.name)
                    summaryRow(title: "Sets Completed", value: "\(setsGoal)")
                    summaryRow(title: "Reps per Set", value: "\(repsGoal)")
                    summaryRow(title: "Accuracy", value: "\(max(poseAccuracy, poseVM.lastRepScore))%")
                    summaryRow(title: "Duration", value: formatDuration(elapsedSeconds))
                }
                .padding(16)
                .background(.white.opacity(0.82), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(Color.black.opacity(0.05), lineWidth: 1)
                )
                .frame(maxWidth: 460)

                Button("Done") {
                    dismiss()
                }
                .buttonStyle(PrimaryActionStyle(colors: [Color(red: 0.42, green: 0.62, blue: 0.53), Color.green]))
                .frame(maxWidth: 460)
            }
            .padding(24)
        }
    }

    private func summaryRow(title: String, value: String) -> some View {
        HStack {
            Text(title)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .fontWeight(.medium)
        }
        .font(.subheadline)
    }

    // MARK: - Helpers

    private func configureSession() {
        sessionStartTime = Date()
        setVoiceEnabled(isVoiceEnabled)
        currentSet = 1
        poseAccuracy = 0
        feedbackTick = 0
        sessionPhase = .alignment
        alignmentState = .positioning
        alignmentProgress = 0
        autoStartCountdown = 5
        transitionCountdown = 3
        isTracking = false

        let category = exercise.category.lowercased()
        if category.contains("shoulder") {
            poseVM.setExercise(.shoulderRaise)
        } else if category.contains("heel") {
            poseVM.setExercise(.heelRaise)
        } else if category.contains("sit") {
            poseVM.setExercise(.sitToStand)
        } else {
            poseVM.setExercise(.shoulderRaise)
        }

        poseVM.targetReps = repsGoal
        poseVM.resetSession()

        feedback = SessionFeedback(
            message: "Step into view and position yourself in the frame.",
            type: .guidance
        )
    }

    private func setVoiceEnabled(_ enabled: Bool) {
        if poseVM.voiceOn != enabled {
            poseVM.toggleVoice()
        }
        isVoiceEnabled = enabled
    }

    private func handleAlignmentTick() {
        guard sessionPhase == .alignment else { return }
        guard alignmentState == .positioning else { return }

        let visible = alignmentJoints.reduce(0) { count, joint in
            count + (poseVM.currentPoints[joint] == nil ? 0 : 1)
        }
        let ratio = Double(visible) / Double(alignmentJoints.count)

        let delta: Double
        switch ratio {
        case 0.85...:
            delta = 10
        case 0.65..<0.85:
            delta = 7
        case 0.45..<0.65:
            delta = 4
        default:
            delta = -2
        }

        alignmentProgress = max(0, min(100, alignmentProgress + delta))
        refreshAlignmentFeedback()

        if alignmentProgress >= 100 {
            alignmentProgress = 100
            alignmentState = .confirmed
            autoStartCountdown = 5
            feedback = SessionFeedback(
                message: "Perfect! Get ready to begin.",
                type: .encouragement
            )
        }
    }

    private func refreshAlignmentFeedback() {
        guard alignmentState == .positioning else { return }

        if alignmentProgress > 60 {
            feedback = SessionFeedback(message: "Almost there, hold steady...", type: .guidance)
        } else if alignmentProgress > 30 {
            feedback = SessionFeedback(message: "Good, keep adjusting your position.", type: .guidance)
        } else {
            feedback = SessionFeedback(message: "Step into view and position yourself in the frame.", type: .guidance)
        }
    }

    private func handleSecondTick() {
        switch sessionPhase {
        case .alignment:
            guard alignmentState == .confirmed else { return }
            if autoStartCountdown > 1 {
                autoStartCountdown -= 1
                feedback = SessionFeedback(
                    message: "Starting in \(autoStartCountdown)...",
                    type: .guidance
                )
            } else {
                startTransition()
            }

        case .transition:
            if transitionCountdown > 1 {
                transitionCountdown -= 1
            } else {
                startExercise()
            }

        case .exercise:
            guard isTracking else { return }
            if poseVM.trackingIssueType != .ok {
                feedback = SessionFeedback(
                    message: poseVM.trackingGuidanceBody,
                    type: poseVM.isSessionActive ? .guidance : .rest
                )
                poseAccuracy = 0
                return
            }
            feedbackTick += 1
            if feedbackTick % 5 == 0 {
                updateExerciseFeedback()
            }

            if poseVM.lastRepScore > 0 {
                poseAccuracy = poseVM.lastRepScore
            } else {
                let estimated = Int((poseVM.angleProgress * 20) + 80)
                poseAccuracy = max(70, min(100, estimated))
            }

        case .completed:
            break
        }
    }

    private func startTransition() {
        guard sessionPhase == .alignment else { return }
        sessionPhase = .transition
        transitionCountdown = 3
        feedback = SessionFeedback(message: "Get ready. Starting in...", type: .guidance)
    }

    private func startExercise() {
        guard sessionPhase == .transition else { return }
        sessionPhase = .exercise
        isTracking = true
        feedbackTick = 0
        sessionStartTime = Date()
        poseVM.targetReps = repsGoal
        poseVM.startSession()
        feedback = SessionFeedback(message: "Let's begin. Follow along with the movements.", type: .guidance)
    }

    private func handleRepChange(_ newReps: Int) {
        guard sessionPhase == .exercise else { return }
        guard newReps >= repsGoal else { return }

        isTracking = false
        poseVM.pauseTracking(reason: .setRest, speakMessage: false)
        feedback = SessionFeedback(
            message: currentSet < setsGoal ? "Set complete! Take a restful moment." : "Final set complete. Great work.",
            type: .rest
        )
    }

    private func handlePause() {
        guard sessionPhase == .exercise else { return }
        guard isTracking else { return }
        isTracking = false
        poseVM.pauseTracking(reason: .manual, speakMessage: false)
        feedback = SessionFeedback(message: "Paused. Take your time and resume when ready.", type: .rest)
    }

    private func handleResume() {
        guard sessionPhase == .exercise else { return }
        guard !isTracking else { return }
        guard poseVM.reps < repsGoal else { return }
        guard poseVM.safetyPauseState == nil else { return }
        isTracking = true
        poseVM.resumeTracking()
        feedback = SessionFeedback(message: "Continuing your practice.", type: .guidance)
    }

    private func handleNextSetOrComplete() {
        guard sessionPhase == .exercise else { return }
        if currentSet < setsGoal {
            currentSet += 1
            isTracking = true
            feedbackTick = 0
            poseVM.resetSession()
            poseVM.targetReps = repsGoal
            poseVM.startSession()
            feedback = SessionFeedback(message: "Starting your next set.", type: .guidance)
        } else {
            completeSession()
        }
    }

    private func completeSession() {
        isTracking = false
        poseVM.markSessionCompleted()
        poseVM.stopSession()
        sessionPhase = .completed
        feedback = SessionFeedback(message: "Session complete.", type: .encouragement)
    }

    private func handleSafetyPrimaryActionFromView() {
        poseVM.handleSafetyPrimaryAction()
        if poseVM.safetyPauseState == nil {
            isTracking = poseVM.isSessionActive
            if isTracking {
                feedback = SessionFeedback(message: "Resumed safely. Continue at a comfortable pace.", type: .guidance)
            }
        }
    }

    private func handleSafetyTryAgainFromView() {
        poseVM.tryAgainAfterSafetyPause()
        isTracking = poseVM.isSessionActive
        if isTracking {
            feedback = SessionFeedback(message: "Reset complete. Start again with smooth movement.", type: .guidance)
        }
    }

    private func handleSafetyEndExerciseFromView() {
        poseVM.endSafetyPause()
        dismiss()
    }

    private func updateExerciseFeedback() {
        let encouragement: [String] = [
            "Beautiful form. You are doing wonderfully.",
            "Excellent alignment on that movement.",
            "You are making great progress."
        ]

        let guidance: [String] = [
            "Breathe with each movement.",
            "Keep your movements smooth and controlled.",
            "Focus on the quality of each movement."
        ]

        if poseVM.reps >= repsGoal {
            feedback = SessionFeedback(message: "Set complete! Take a restful moment.", type: .rest)
            return
        }

        if poseVM.lastRepScore >= 85 {
            feedback = SessionFeedback(message: encouragement.randomElement() ?? encouragement[0], type: .encouragement)
        } else {
            feedback = SessionFeedback(message: guidance.randomElement() ?? guidance[0], type: .guidance)
        }
    }

    private func feedbackTypeTitle(_ type: FeedbackType) -> String {
        switch type {
        case .encouragement: return "Encouragement"
        case .guidance: return "Guidance"
        case .rest: return "Rest"
        }
    }

    private func feedbackBackground(_ type: FeedbackType) -> LinearGradient {
        switch type {
        case .encouragement:
            return LinearGradient(
                colors: [Color(red: 0.90, green: 0.98, blue: 0.94), Color(red: 0.88, green: 0.97, blue: 0.93)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .guidance:
            return LinearGradient(
                colors: [Color(red: 0.90, green: 0.95, blue: 1.0), Color(red: 0.92, green: 0.94, blue: 1.0)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .rest:
            return LinearGradient(
                colors: [Color(red: 0.93, green: 0.92, blue: 1.0), Color(red: 0.90, green: 0.95, blue: 1.0)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    private func formatDuration(_ seconds: Int) -> String {
        let safe = max(0, seconds)
        return String(format: "%02d:%02d", safe / 60, safe % 60)
    }

    @ViewBuilder
    private func sessionIconButton(systemName: String, lightStyle: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(lightStyle ? Color.gray.opacity(0.85) : .white)
                .frame(width: 48, height: 48)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(lightStyle ? Color.white.opacity(0.88) : Color.white.opacity(0.12))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(lightStyle ? Color.black.opacity(0.06) : Color.white.opacity(0.2), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }
}

private struct PrimaryActionStyle: ButtonStyle {
    let colors: [Color]

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                LinearGradient(
                    colors: colors,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 24, style: .continuous)
            )
            .scaleEffect(configuration.isPressed ? 0.99 : 1)
            .animation(.easeInOut(duration: 0.15), value: configuration.isPressed)
    }
}

private struct SecondaryActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.primary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(Color.white)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(Color.gray.opacity(0.25), lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.99 : 1)
            .animation(.easeInOut(duration: 0.15), value: configuration.isPressed)
    }
}

private struct ReferenceStickFigureView: View {
    let currentStepIndex: Int

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let centerX = w * 0.5
            let centerY = h * 0.28

            let activeIndex = min(max(currentStepIndex, 0), 3)
            let rightArmEnd: CGPoint = {
                switch activeIndex {
                case 0: return CGPoint(x: centerX + w * 0.16, y: centerY + h * 0.20)
                case 1: return CGPoint(x: centerX + w * 0.20, y: centerY + h * 0.04)
                case 2: return CGPoint(x: centerX + w * 0.24, y: centerY + h * 0.02)
                default: return CGPoint(x: centerX + w * 0.16, y: centerY + h * 0.20)
                }
            }()

            ZStack {
                // torso
                Path { path in
                    path.move(to: CGPoint(x: centerX, y: centerY))
                    path.addLine(to: CGPoint(x: centerX, y: centerY + h * 0.26))
                }
                .stroke(Color.purple, lineWidth: 4)

                // right arm (active)
                Path { path in
                    path.move(to: CGPoint(x: centerX, y: centerY + h * 0.03))
                    path.addLine(to: rightArmEnd)
                }
                .stroke(Color.green, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .animation(.easeInOut(duration: 0.35), value: rightArmEnd)

                // left arm
                Path { path in
                    path.move(to: CGPoint(x: centerX, y: centerY + h * 0.03))
                    path.addLine(to: CGPoint(x: centerX - w * 0.18, y: centerY + h * 0.20))
                }
                .stroke(Color.purple, lineWidth: 4)

                // legs
                Path { path in
                    path.move(to: CGPoint(x: centerX, y: centerY + h * 0.26))
                    path.addLine(to: CGPoint(x: centerX - w * 0.10, y: centerY + h * 0.46))
                    path.move(to: CGPoint(x: centerX, y: centerY + h * 0.26))
                    path.addLine(to: CGPoint(x: centerX + w * 0.10, y: centerY + h * 0.46))
                }
                .stroke(Color.purple, lineWidth: 4)

                // head
                Circle()
                    .stroke(Color.purple, lineWidth: 4)
                    .frame(width: w * 0.13, height: w * 0.13)
                    .position(x: centerX, y: centerY - h * 0.10)
            }
        }
    }
}
