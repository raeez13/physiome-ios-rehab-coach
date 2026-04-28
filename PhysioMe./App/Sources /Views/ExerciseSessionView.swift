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

private enum PauseFlowDestination: Identifiable, Equatable {
    case actionMenu(PauseActionSheetSource)
    case painReport(PauseActionSheetSource)
    case difficulty(PauseActionSheetSource)
    case breakTime(PauseActionSheetSource, Int)

    var id: String {
        switch self {
        case let .actionMenu(source):
            return "action-\(source.rawValue)"
        case let .painReport(source):
            return "pain-\(source.rawValue)"
        case let .difficulty(source):
            return "difficulty-\(source.rawValue)"
        case let .breakTime(source, seconds):
            return "break-\(source.rawValue)-\(seconds)"
        }
    }

    var source: PauseActionSheetSource {
        switch self {
        case let .actionMenu(source),
             let .painReport(source),
             let .difficulty(source),
             let .breakTime(source, _):
            return source
        }
    }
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
    @State private var pauseFlowDestination: PauseFlowDestination?
    @State private var difficultyAdjustments = DifficultyAdjustmentSelection()
#if DEBUG
    @State private var showDebugSettings = false
#endif

    @State private var feedback = SessionFeedback(
        message: "Step into view and position yourself in the frame.",
        type: .guidance
    )

    private let alignmentTicker = Timer.publish(every: 0.45, on: .main, in: .common).autoconnect()
    private let secondTicker = Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()

    private var setsGoal: Int { max(1, exercise.sets) }
    private var repsGoal: Int { max(1, exercise.reps) }
    private var effectiveRepsGoal: Int { effectiveRepsGoal(for: difficultyAdjustments) }
    private var suggestedBreakDuration: Int { difficultyAdjustments.shortRest ? 45 : 30 }
    private var poseExercise: Exercise { exercise.poseExercise }
    private var activeProfile: ExerciseProfile { poseExercise.profile }
    private var alignmentConfig: ExerciseAlignmentConfig { activeProfile.alignment }
    private var sessionSteps: [ExerciseStepDefinition] { activeProfile.sessionSteps }
    private var coachPreferredSide: ExerciseSide? {
        if let preferredSide = exercise.preferredSide {
            return preferredSide
        }

        switch poseVM.activeExerciseSideLabel?.lowercased() {
        case "left":
            return .left
        case "right":
            return .right
        default:
            return nil
        }
    }
    private var alignmentPreviewAspectRatio: CGFloat {
        switch alignmentConfig.guideStyle {
        case .supine:
            return 16.0 / 9.0
        case .standing, .squat:
            return 16.0 / 9.0
        }
    }

    private var currentStepIndex: Int {
        switch poseVM.movementPhase {
        case .start: return 0
        case .raising: return 1
        case .holding: return 2
        case .lowering: return 3
        }
    }

    private var safeStepIndex: Int {
        min(max(currentStepIndex, 0), max(sessionSteps.count - 1, 0))
    }

    private var elapsedSeconds: Int {
        Int(Date().timeIntervalSince(sessionStartTime))
    }

    private var useSideBySideLayout: Bool {
        horizontalSizeClass == .regular
    }

    var body: some View {
        ZStack {
            // The session is deliberately staged: alignment first, then countdown, then
            // active tracking. That prevents rep counting from starting before the user
            // has a usable camera position.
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
                pauseFlowDestination = nil
                feedback = SessionFeedback(
                    message: "Paused for safety. Follow the on-screen options to continue.",
                    type: .rest
                )
            }
        }
        .onChange(of: poseVM.pauseActionSheetRequest) { _, request in
            guard sessionPhase == .exercise else { return }
            guard let request else { return }
            isTracking = false
            pauseFlowDestination = .actionMenu(request.source)
            feedback = SessionFeedback(
                message: request.source == .gesture
                    ? "Session paused. Choose what you need next."
                    : "Paused. Choose what you need next.",
                type: .rest
            )
            poseVM.clearPauseActionSheetRequest()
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
                .aspectRatio(alignmentPreviewAspectRatio, contentMode: .fit)
                .frame(maxHeight: 430)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(alignmentConfig.tips.enumerated()), id: \.offset) { item in
                        let tip = item.element
                        alignmentTipPill(
                            icon: tip.icon,
                            text: tip.text,
                            highlighted: alignmentProgress >= tip.highlightThreshold
                        )
                    }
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
            return alignmentConfig.confirmedPrompt
        }
        if alignmentProgress < 35 {
            return alignmentConfig.lowStatus
        }
        if alignmentProgress < 75 {
            return alignmentConfig.midStatus
        }
        return alignmentConfig.highStatus
    }

    private var alignmentCameraFrame: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(Color.black.opacity(0.65))

            ZStack {
                // This small live preview is still the real tracking camera. The coach
                // demo behind it is instructional only and never drives pose analysis.
                CameraView(
                    sampleHandler: poseVM.handleSampleBuffer,
                    desiredZoomFactor: poseExercise.defaultCameraZoomFactor
                )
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
                let guideFrame = alignmentGuideFrameRect(for: geo.size)
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(
                        alignmentState == .confirmed ? Color.green.opacity(0.9) : Color.white.opacity(0.52),
                        style: StrokeStyle(lineWidth: 2, dash: [10, 8])
                    )
                    .frame(
                        width: guideFrame.size.width,
                        height: guideFrame.size.height
                    )
                    .position(
                        x: guideFrame.midX,
                        y: guideFrame.midY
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
                alignmentGuidePath(for: geo.size)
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

    private func alignmentGuideFrameRect(for size: CGSize) -> CGRect {
        switch alignmentConfig.guideStyle {
        case .standing:
            let height = size.height * 0.82
            let width = min(size.width * 0.42, height * 0.62)
            return CGRect(
                x: (size.width - width) * 0.5,
                y: (size.height - height) * 0.5,
                width: width,
                height: height
            )
        case .squat:
            let height = size.height * 0.80
            let width = min(size.width * 0.50, height * 0.78)
            return CGRect(
                x: (size.width - width) * 0.5,
                y: (size.height - height) * 0.5,
                width: width,
                height: height
            )
        case .supine:
            let width = size.width * 0.88
            let height = min(size.height * 0.54, width * 0.46)
            return CGRect(
                x: (size.width - width) * 0.5,
                y: (size.height - height) * 0.5,
                width: width,
                height: height
            )
        }
    }

    private func alignmentGuidePath(for size: CGSize) -> Path {
        switch alignmentConfig.guideStyle {
        case .standing:
            return standingAlignmentGuidePath(in: alignmentGuideFrameRect(for: size))
        case .squat:
            return squatAlignmentGuidePath(in: alignmentGuideFrameRect(for: size))
        case .supine:
            return supineAlignmentGuidePath(in: alignmentGuideFrameRect(for: size))
        }
    }

    private func standingAlignmentGuidePath(in rect: CGRect) -> Path {
        Path { path in
            let width = rect.width
            let height = rect.height
            let minX = rect.minX
            let minY = rect.minY
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: minX + width * x, y: minY + height * y)
            }
            path.addEllipse(
                in: CGRect(
                    x: minX + width * 0.40,
                    y: minY + height * 0.06,
                    width: width * 0.20,
                    height: width * 0.20
                )
            )
            path.move(to: point(0.50, 0.23))
            path.addLine(to: point(0.50, 0.57))
            path.move(to: point(0.50, 0.30))
            path.addLine(to: point(0.32, 0.44))
            path.move(to: point(0.50, 0.30))
            path.addLine(to: point(0.68, 0.44))
            path.move(to: point(0.50, 0.57))
            path.addLine(to: point(0.41, 0.82))
            path.move(to: point(0.50, 0.57))
            path.addLine(to: point(0.59, 0.82))
        }
    }

    private func squatAlignmentGuidePath(in rect: CGRect) -> Path {
        Path { path in
            let width = rect.width
            let height = rect.height
            let minX = rect.minX
            let minY = rect.minY
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: minX + width * x, y: minY + height * y)
            }
            path.addEllipse(
                in: CGRect(
                    x: minX + width * 0.40,
                    y: minY + height * 0.06,
                    width: width * 0.20,
                    height: width * 0.20
                )
            )
            path.move(to: point(0.50, 0.24))
            path.addLine(to: point(0.50, 0.50))
            path.move(to: point(0.50, 0.30))
            path.addLine(to: point(0.28, 0.44))
            path.move(to: point(0.50, 0.30))
            path.addLine(to: point(0.72, 0.44))
            path.move(to: point(0.50, 0.50))
            path.addLine(to: point(0.38, 0.66))
            path.addLine(to: point(0.28, 0.82))
            path.move(to: point(0.50, 0.50))
            path.addLine(to: point(0.62, 0.66))
            path.addLine(to: point(0.72, 0.82))
        }
    }

    private func supineAlignmentGuidePath(in rect: CGRect) -> Path {
        Path { path in
            let width = rect.width
            let height = rect.height
            let minX = rect.minX
            let minY = rect.minY
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: minX + width * x, y: minY + height * y)
            }
            path.addEllipse(
                in: CGRect(
                    x: minX + width * 0.08,
                    y: minY + height * 0.39,
                    width: width * 0.14,
                    height: width * 0.14
                )
            )
            path.move(to: point(0.22, 0.47))
            path.addLine(to: point(0.54, 0.47))
            path.move(to: point(0.31, 0.47))
            path.addLine(to: point(0.40, 0.34))
            path.move(to: point(0.31, 0.47))
            path.addLine(to: point(0.40, 0.60))
            path.move(to: point(0.54, 0.47))
            path.addLine(to: point(0.80, 0.34))
            path.move(to: point(0.54, 0.47))
            path.addLine(to: point(0.86, 0.50))
        }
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

            Text(alignmentState == .confirmed ? alignmentConfig.confirmedPrompt : alignmentConfig.progressPrompt)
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
                ReferenceStickFigureView(
                    style: activeProfile.referencePoseStyle,
                    currentStepIndex: 1,
                    activeSide: poseVM.activeExerciseSideLabel
                )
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

            if let destination = pauseFlowDestination {
                pauseFlowOverlay(for: destination)
                    .transition(pauseFlowTransition(for: destination))
                    .zIndex(19)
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
                            exerciseLine: poseVM.mlDebugExerciseLine,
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
        HStack(spacing: 18) {
            HStack(spacing: 14) {
                sessionIconButton(systemName: "xmark", lightStyle: true) {
                    dismiss()
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(exercise.name)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Color(red: 0.15, green: 0.20, blue: 0.29))
                    Text("In Progress")
                        .font(.system(size: 15, weight: .regular))
                        .foregroundStyle(Color(red: 0.40, green: 0.46, blue: 0.56))
                }
            }

            Spacer(minLength: 8)

            HStack(spacing: 18) {
                statColumn(title: "Sets", value: "\(currentSet)", total: "\(setsGoal)")
                Divider().frame(height: 34)
                statColumn(title: "Reps", value: "\(poseVM.reps)", total: "\(effectiveRepsGoal)")
                Divider().frame(height: 34)
                timeStatColumn
            }

            Spacer(minLength: 8)

            HStack(spacing: 12) {
                Button(action: handlePause) {
                    HStack(spacing: 10) {
                        Image(systemName: "pause.fill")
                            .font(.system(size: 14, weight: .semibold))
                        Text("Pause")
                            .font(.system(size: 17, weight: .medium))
                    }
                    .foregroundStyle(Color(red: 0.22, green: 0.27, blue: 0.37))
                    .padding(.horizontal, 22)
                    .padding(.vertical, 16)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.white)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(Color(red: 0.86, green: 0.89, blue: 0.93), lineWidth: 1)
                    )
                    .shadow(color: Color.black.opacity(0.10), radius: 10, x: 0, y: 6)
                }
                .buttonStyle(.plain)
                .disabled(!isTracking)
                .opacity(isTracking ? 1 : 0.55)

                sessionIconButton(
                    systemName: isVoiceEnabled ? "speaker.wave.2.fill" : "speaker.slash.fill",
                    lightStyle: true
                ) {
                    setVoiceEnabled(!isVoiceEnabled)
                }

                sessionIconButton(systemName: "gearshape", lightStyle: true) {
                    handleSettingsTap()
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .background(Color.white.opacity(0.88))
        .overlay(Rectangle().fill(Color.black.opacity(0.05)).frame(height: 1), alignment: .bottom)
        .shadow(color: Color.black.opacity(0.04), radius: 10, x: 0, y: 4)
#if DEBUG
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 2.0).onEnded { _ in
                showDebugSettings = true
            }
        )
#endif
    }

    private func statColumn(title: String, value: String, total: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(Color(red: 0.40, green: 0.46, blue: 0.56))
            Text("\(value)")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color(red: 0.15, green: 0.20, blue: 0.29))
            + Text("/\(total)")
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(Color(red: 0.40, green: 0.46, blue: 0.56))
        }
    }

    private var timeStatColumn: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Time")
                .font(.system(size: 13, weight: .regular))
                .foregroundStyle(Color(red: 0.40, green: 0.46, blue: 0.56))

            HStack(spacing: 8) {
                Image(systemName: "clock")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color(red: 0.40, green: 0.46, blue: 0.56))
                Text(poseVM.sessionTimeString)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Color(red: 0.15, green: 0.20, blue: 0.29))
            }
        }
    }

    private var referenceColumn: some View {
        VStack(alignment: .leading, spacing: 16) {
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(Color.white)

                CoachAvatarView(
                    exercise: poseExercise,
                    preferredSide: coachPreferredSide,
                    isSessionActive: sessionPhase == .exercise,
                    isPaused: !isTracking || poseVM.safetyPauseState != nil || pauseFlowDestination != nil
                ) {
                    ReferenceStickFigureView(
                        style: activeProfile.referencePoseStyle,
                        currentStepIndex: safeStepIndex,
                        activeSide: poseVM.activeExerciseSideLabel
                    )
                    .padding(.horizontal, 20)
                    .padding(.vertical, 22)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Coach Demo")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Color(red: 0.44, green: 0.49, blue: 0.58))
                    Text("Step \(safeStepIndex + 1) of \(sessionSteps.count)")
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(Color(red: 0.15, green: 0.20, blue: 0.29))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color.white.opacity(0.95), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .shadow(color: Color.black.opacity(0.08), radius: 10, x: 0, y: 6)
                .padding(.top, 20)
                .padding(.leading, 20)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                cameraPiPView
                    .padding(22)
            }
            .frame(height: 520)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 32, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 32, style: .continuous)
                    .stroke(Color(red: 0.90, green: 0.93, blue: 0.97), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.07), radius: 18, x: 0, y: 10)

            sessionMetricsGrid
        }
    }

    private var cameraPiPView: some View {
        ZStack(alignment: .bottomTrailing) {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.black.opacity(0.9))

            ZStack {
                CameraView(
                    sampleHandler: poseVM.handleSampleBuffer,
                    desiredZoomFactor: poseExercise.defaultCameraZoomFactor
                )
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

            if poseVM.isPauseGestureHoldActive {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.black.opacity(0.76))

                    VStack(spacing: 10) {
                        ZStack {
                            Circle()
                                .stroke(Color.white.opacity(0.24), lineWidth: 5)
                                .frame(width: 72, height: 72)

                            Circle()
                                .trim(from: 0, to: CGFloat(max(0, min(1, poseVM.pauseGestureProgress))))
                                .stroke(Color.green, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                                .frame(width: 72, height: 72)

                            Image(systemName: "hand.raised.fill")
                                .font(.title2.weight(.semibold))
                                .foregroundStyle(.white)
                        }

                        Text("Hold to pause")
                            .font(.headline)
                            .foregroundStyle(.white)

                        Text("Keep your hand still")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.72))
                    }
                }
                .padding(8)
            }

            if poseVM.showPauseGestureConfirmation {
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.black.opacity(0.78))

                    VStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 40))
                            .foregroundStyle(.green)

                        Text("Session paused")
                            .font(.headline)
                            .foregroundStyle(.white)
                    }
                }
                .padding(8)
            }

            HStack {
                Text("You")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                Spacer()

                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(Color.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(10)

            if isTracking && poseVM.safetyPauseState == nil && pauseFlowDestination == nil && !poseVM.showPauseGestureConfirmation {
                Text("Hold open palm to pause")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.black.opacity(0.58), in: Capsule())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                    .padding(8)
            }
        }
        .frame(width: 180, height: 220)
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.85), lineWidth: 2)
        )
        .shadow(color: .black.opacity(0.35), radius: 10, x: 0, y: 6)
    }

    private var sessionMetricsGrid: some View {
        LazyVGrid(columns: metricGridColumns, spacing: 14) {
            sessionMetricCard(
                title: "POSTURE",
                value: "\(postureMetricValue)%",
                subtitle: postureMetricSubtitle,
                accent: Color(red: 0.29, green: 0.72, blue: 0.38),
                icon: "checkmark.circle.fill"
            )

            sessionMetricCard(
                title: "TEMPO",
                value: "\(tempoMetricValue)%",
                subtitle: tempoMetricSubtitle,
                accent: Color(red: 0.23, green: 0.54, blue: 0.96),
                icon: "circle.fill"
            )

            sessionMetricCard(
                title: "RANGE",
                value: "\(rangeMetricValue)%",
                subtitle: rangeMetricSubtitle,
                accent: Color(red: 0.58, green: 0.24, blue: 0.98),
                icon: "plus"
            )

            sessionMetricCard(
                title: "TRACKING",
                value: trackingMetricTitle,
                subtitle: trackingMetricSubtitle,
                accent: Color(red: 0.32, green: 0.73, blue: 0.62),
                icon: "circle.fill"
            )
        }
    }

    private var metricGridColumns: [GridItem] {
        if horizontalSizeClass == .regular {
            return Array(repeating: GridItem(.flexible(), spacing: 14), count: 4)
        }
        return Array(repeating: GridItem(.flexible(), spacing: 12), count: 2)
    }

    private func sessionMetricCard(
        title: String,
        value: String,
        subtitle: String,
        accent: Color,
        icon: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(accent.opacity(0.15))
                        .frame(width: 36, height: 36)
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(accent)
                }

                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color(red: 0.44, green: 0.49, blue: 0.58))
            }

            Text(value)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color(red: 0.15, green: 0.20, blue: 0.29))

            Text(subtitle)
                .font(.system(size: 14, weight: .regular))
                .foregroundStyle(Color(red: 0.31, green: 0.36, blue: 0.46))
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background(Color.white.opacity(0.92), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color(red: 0.87, green: 0.90, blue: 0.94), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.04), radius: 8, x: 0, y: 4)
    }

    private var postureMetricValue: Int {
        if poseVM.lastRepScore > 0 { return poseVM.lastRepScore }
        if poseAccuracy > 0 { return poseAccuracy }
        return 92
    }

    private var postureMetricSubtitle: String {
        postureMetricValue >= 90 ? "Excellent form" : "Steady movement"
    }

    private var tempoMetricValue: Int {
        let base = poseVM.lastRepScore > 0 ? poseVM.lastRepScore - 4 : 88
        return max(72, min(99, base))
    }

    private var tempoMetricSubtitle: String {
        difficultyAdjustments.slowPace ? "Adjusted pace" : "Good pace"
    }

    private var rangeMetricValue: Int {
        let estimated = poseVM.lastRepScore > 0 ? poseVM.lastRepScore - 7 : Int(85 + (poseVM.angleProgress * 8))
        return max(68, min(98, estimated))
    }

    private var rangeMetricSubtitle: String {
        difficultyAdjustments.easierVersion ? "Gentler range" : "On target"
    }

    private var trackingMetricTitle: String {
        poseVM.trackingIssueType == .ok ? "Excellent" : "Checking"
    }

    private var trackingMetricSubtitle: String {
        poseVM.trackingIssueType == .ok ? "All joints visible" : poseVM.trackingGuidanceTitle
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

            let step = sessionSteps[safeStepIndex]
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(step.focusArea)
                            .font(.title3.weight(.semibold))
                        Text(currentStepDurationText(step))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("\(safeStepIndex + 1)/\(sessionSteps.count)")
                            .font(.subheadline.weight(.medium))
                        if let activeSide = poseVM.activeExerciseSideLabel {
                            Text(activeSide)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color(red: 0.27, green: 0.50, blue: 0.39))
                        }
                    }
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
                ForEach(sessionSteps) { step in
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

    private func fullSequenceRow(step: ExerciseStepDefinition, isCurrent: Bool, isDone: Bool) -> some View {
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

    private func currentStepDurationText(_ step: ExerciseStepDefinition) -> String {
        guard poseVM.movementPhase == .holding, poseVM.holdSecondsRemaining > 0, poseVM.holdProgress > 0 else {
            return step.duration
        }

        let target = activeProfile.engine.repRules.requiredHoldSeconds
        guard target > 0 else { return step.duration }

        let elapsed = max(0, target - poseVM.holdSecondsRemaining)
        return String(format: "Hold %.1fs / %.1fs", elapsed, target)
    }

    @ViewBuilder
    private var exerciseFooter: some View {
        if !isTracking {
            VStack(spacing: 10) {
                if poseVM.reps < effectiveRepsGoal {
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

                if poseVM.reps >= effectiveRepsGoal {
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

    @ViewBuilder
    private func pauseFlowOverlay(for destination: PauseFlowDestination) -> some View {
        switch destination {
        case let .actionMenu(source):
            PauseActionSheetView(
                onReportPain: {
                    openPainReport(from: source)
                },
                onTooHard: {
                    openDifficultyHelp(from: source)
                },
                onNeedBreak: {
                    openBreak(from: source, seconds: suggestedBreakDuration)
                },
                onResume: {
                    resumePractice(message: "Continuing your practice.")
                }
            )
        case let .painReport(source):
            PainReportSheetView(
                onBack: {
                    pauseFlowDestination = .actionMenu(source)
                },
                onContinue: { report in
                    poseVM.submitDetailedPainReport(report, source: source)
                    resumePractice(message: "Thanks for letting me know. Continue gently.")
                },
                onReduceDifficulty: { report in
                    poseVM.submitDetailedPainReport(report, source: source)
                    openDifficultyHelp(from: source)
                },
                onEndSession: { report in
                    poseVM.submitDetailedPainReport(report, source: source)
                    endSessionFromPauseFlow(message: "Ended after pain report.")
                }
            )
        case let .difficulty(source):
            DifficultyAdjustmentsSheetView(
                onBack: {
                    pauseFlowDestination = .actionMenu(source)
                },
                onApply: { selection in
                    applyDifficultyAdjustments(selection, from: source)
                },
                onCancel: {
                    pauseFlowDestination = .actionMenu(source)
                }
            )
        case let .breakTime(_, seconds):
            BreakRestSheetView(
                suggestedSeconds: seconds,
                onResume: {
                    poseVM.recordBreakResumed(seconds: seconds)
                    resumePractice(message: "Welcome back. Continue at a comfortable pace.")
                },
                onEndSession: {
                    endSessionFromPauseFlow(message: "Ended during break.")
                }
            )
        }
    }

    private func pauseFlowTransition(for destination: PauseFlowDestination) -> AnyTransition {
        switch destination {
        case .painReport:
            return .move(edge: .trailing).combined(with: .opacity)
        case .actionMenu, .difficulty, .breakTime:
            return .scale(scale: 0.98).combined(with: .opacity)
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
                    summaryRow(title: "Reps per Set", value: "\(effectiveRepsGoal)")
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
        pauseFlowDestination = nil
        difficultyAdjustments = DifficultyAdjustmentSelection()

        poseVM.setExercise(exercise.poseExercise, preferredSide: exercise.preferredSide)

        poseVM.targetReps = effectiveRepsGoal
        poseVM.resetSession()

        feedback = SessionFeedback(
            message: alignmentConfig.initialFeedback,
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

        let alignmentJoints = alignmentConfig.joints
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
                message: alignmentConfig.confirmedFeedback,
                type: .encouragement
            )
        }
    }

    private func refreshAlignmentFeedback() {
        guard alignmentState == .positioning else { return }

        if alignmentProgress > 60 {
            feedback = SessionFeedback(message: alignmentConfig.highFeedback, type: .guidance)
        } else if alignmentProgress > 30 {
            feedback = SessionFeedback(message: alignmentConfig.midFeedback, type: .guidance)
        } else {
            feedback = SessionFeedback(message: alignmentConfig.initialFeedback, type: .guidance)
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
            updateExerciseFeedback()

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
        poseVM.targetReps = effectiveRepsGoal
        poseVM.startSession()
        feedback = SessionFeedback(message: "Let's begin. Follow along with the movements.", type: .guidance)
    }

    private func handleRepChange(_ newReps: Int) {
        guard sessionPhase == .exercise else { return }
        guard newReps >= effectiveRepsGoal else { return }

        isTracking = false
        poseVM.pauseTracking(reason: .setRest, speakMessage: false)
        feedback = SessionFeedback(
            message: currentSet < setsGoal ? "Set complete! Take a restful moment." : "Final set complete. Great work.",
            type: .rest
        )
    }

    private func effectiveRepsGoal(for adjustments: DifficultyAdjustmentSelection) -> Int {
        guard adjustments.reduceReps else { return repsGoal }
        return max(1, repsGoal - min(2, max(1, repsGoal / 4)))
    }

    private func mergedDifficultyAdjustments(with selection: DifficultyAdjustmentSelection) -> DifficultyAdjustmentSelection {
        DifficultyAdjustmentSelection(
            slowPace: difficultyAdjustments.slowPace || selection.slowPace,
            reduceReps: difficultyAdjustments.reduceReps || selection.reduceReps,
            shortRest: difficultyAdjustments.shortRest || selection.shortRest,
            easierVersion: difficultyAdjustments.easierVersion || selection.easierVersion
        )
    }

    private func resumePractice(message: String = "Continuing your practice.") {
        guard sessionPhase == .exercise else { return }
        guard !isTracking else { return }
        guard poseVM.reps < effectiveRepsGoal else { return }
        guard poseVM.safetyPauseState == nil else { return }

        pauseFlowDestination = nil
        isTracking = true
        poseVM.resumeTracking()
        feedback = SessionFeedback(message: message, type: .guidance)
    }

    private func handlePause() {
        guard sessionPhase == .exercise else { return }
        guard isTracking else { return }
        isTracking = false
        poseVM.triggerManualPauseFlow()
        feedback = SessionFeedback(message: "Paused. Take your time and choose what you need.", type: .rest)
    }

    private func handleSettingsTap() {
#if DEBUG
        showDebugSettings = true
#endif
    }

    private func handleResume() {
        resumePractice()
    }

    private func openPainReport(from source: PauseActionSheetSource) {
        poseVM.recordPainReportStarted(source: source)
        pauseFlowDestination = .painReport(source)
    }

    private func openDifficultyHelp(from source: PauseActionSheetSource) {
        poseVM.recordDifficultyHelpOpened(source: source)
        pauseFlowDestination = .difficulty(source)
    }

    private func openBreak(from source: PauseActionSheetSource, seconds: Int) {
        poseVM.recordBreakStarted(seconds: seconds)
        pauseFlowDestination = .breakTime(source, seconds)
        feedback = SessionFeedback(message: "Take a short break. Resume when you feel ready.", type: .rest)
    }

    private func applyDifficultyAdjustments(_ selection: DifficultyAdjustmentSelection, from source: PauseActionSheetSource) {
        let merged = mergedDifficultyAdjustments(with: selection)
        difficultyAdjustments = merged
        poseVM.recordDifficultyChangesApplied(selection)

        let updatedRepsGoal = effectiveRepsGoal(for: merged)
        poseVM.targetReps = updatedRepsGoal

        if poseVM.reps >= updatedRepsGoal {
            pauseFlowDestination = nil
            isTracking = false
            poseVM.pauseTracking(reason: .setRest, speakMessage: false)
            feedback = SessionFeedback(
                message: currentSet < setsGoal
                    ? "Adjusted target reached. You're ready for the next step."
                    : "Adjusted target reached. Great work.",
                type: .rest
            )
            return
        }

        if selection.shortRest {
            openBreak(from: source, seconds: merged.shortRest ? 45 : 30)
            return
        }

        resumePractice(message: "We've made this session a little easier. Continue at your pace.")
    }

    private func endSessionFromPauseFlow(message: String) {
        pauseFlowDestination = nil
        isTracking = false
        poseVM.recordSessionEndedFromSafetyFlow(message: message)
        poseVM.stopSession()
        dismiss()
    }

    private func handleNextSetOrComplete() {
        guard sessionPhase == .exercise else { return }
        if currentSet < setsGoal {
            currentSet += 1
            isTracking = true
            feedbackTick = 0
            poseVM.resetSession()
            poseVM.targetReps = effectiveRepsGoal
            poseVM.startSession()
            feedback = SessionFeedback(message: "Starting your next set.", type: .guidance)
        } else {
            completeSession()
        }
    }

    private func completeSession() {
        pauseFlowDestination = nil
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
        poseVM.recordSessionEndedFromSafetyFlow(message: "Ended from safety pause overlay.")
        poseVM.endSafetyPause()
        dismiss()
    }

    private func updateExerciseFeedback() {
        if poseVM.reps >= effectiveRepsGoal {
            feedback = SessionFeedback(message: "Set complete! Take a restful moment.", type: .rest)
            return
        }

        let message = poseVM.hint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty else { return }
        let type: FeedbackType = poseVM.lastRepScore >= 85 && poseVM.movementPhase == .holding ? .encouragement : .guidance
        feedback = SessionFeedback(message: message, type: type)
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

struct PrimaryActionStyle: ButtonStyle {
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

struct ReferenceStickFigureView: View {
    let style: ReferencePoseStyle
    let currentStepIndex: Int
    let activeSide: String?

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let centerX = w * 0.5
            let activeIndex = min(max(currentStepIndex, 0), 3)
            ZStack {
                switch style {
                case .shoulderRaise:
                    shoulderRaiseFigure(w: w, h: h, centerX: centerX, activeIndex: activeIndex)
                case .sitToStand:
                    sitToStandFigure(w: w, h: h, centerX: centerX, activeIndex: activeIndex)
                case .heelRaise:
                    heelRaiseFigure(w: w, h: h, centerX: centerX, activeIndex: activeIndex)
                case .deepSquat:
                    deepSquatFigure(w: w, h: h, centerX: centerX, activeIndex: activeIndex)
                case .activeStraightLegRaise:
                    activeStraightLegRaiseFigure(
                        w: w,
                        h: h,
                        centerX: centerX,
                        activeIndex: activeIndex,
                        activeSide: activeSide
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func shoulderRaiseFigure(w: CGFloat, h: CGFloat, centerX: CGFloat, activeIndex: Int) -> some View {
        let centerY = h * 0.28
        let rightArmEnd: CGPoint = {
            switch activeIndex {
            case 0: return CGPoint(x: centerX + w * 0.16, y: centerY + h * 0.20)
            case 1: return CGPoint(x: centerX + w * 0.20, y: centerY + h * 0.04)
            case 2: return CGPoint(x: centerX + w * 0.24, y: centerY + h * 0.02)
            default: return CGPoint(x: centerX + w * 0.16, y: centerY + h * 0.20)
            }
        }()

        basicStickFigure(
            headCenter: CGPoint(x: centerX, y: centerY - h * 0.10),
            torsoTop: CGPoint(x: centerX, y: centerY),
            torsoBottom: CGPoint(x: centerX, y: centerY + h * 0.26),
            leftArmEnd: CGPoint(x: centerX - w * 0.18, y: centerY + h * 0.20),
            rightArmEnd: rightArmEnd,
            leftLegEnd: CGPoint(x: centerX - w * 0.10, y: centerY + h * 0.46),
            rightLegEnd: CGPoint(x: centerX + w * 0.10, y: centerY + h * 0.46),
            activeLeftArm: false,
            activeRightArm: true,
            activeLeftLeg: false,
            activeRightLeg: false,
            w: w
        )
    }

    @ViewBuilder
    private func sitToStandFigure(w: CGFloat, h: CGFloat, centerX: CGFloat, activeIndex: Int) -> some View {
        let standing = activeIndex >= 2
        let torsoTop = CGPoint(x: centerX, y: standing ? h * 0.26 : h * 0.40)
        let torsoBottom = CGPoint(x: centerX, y: standing ? h * 0.54 : h * 0.62)
        let headCenter = CGPoint(x: centerX, y: torsoTop.y - h * 0.12)
        let kneeY = standing ? h * 0.76 : h * 0.72
        let leftLegEnd = CGPoint(x: centerX - w * 0.12, y: h * 0.88)
        let rightLegEnd = CGPoint(x: centerX + w * 0.12, y: h * 0.88)
        let leftArmEnd = CGPoint(x: centerX - w * 0.18, y: torsoTop.y + h * 0.18)
        let rightArmEnd = CGPoint(x: centerX + w * 0.18, y: torsoTop.y + h * 0.18)

        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.gray.opacity(0.28), lineWidth: 3)
                .frame(width: w * 0.34, height: h * 0.16)
                .position(x: centerX, y: h * 0.70)

            basicStickFigure(
                headCenter: headCenter,
                torsoTop: torsoTop,
                torsoBottom: torsoBottom,
                leftArmEnd: leftArmEnd,
                rightArmEnd: rightArmEnd,
                leftLegEnd: leftLegEnd,
                rightLegEnd: rightLegEnd,
                kneeY: kneeY,
                activeLeftArm: false,
                activeRightArm: false,
                activeLeftLeg: activeIndex >= 1,
                activeRightLeg: activeIndex >= 1,
                w: w
            )
        }
    }

    @ViewBuilder
    private func heelRaiseFigure(w: CGFloat, h: CGFloat, centerX: CGFloat, activeIndex: Int) -> some View {
        let centerY = h * 0.28
        let heelLift = activeIndex >= 1 ? h * 0.06 : 0
        basicStickFigure(
            headCenter: CGPoint(x: centerX, y: centerY - h * 0.10),
            torsoTop: CGPoint(x: centerX, y: centerY),
            torsoBottom: CGPoint(x: centerX, y: centerY + h * 0.26),
            leftArmEnd: CGPoint(x: centerX - w * 0.18, y: centerY + h * 0.20),
            rightArmEnd: CGPoint(x: centerX + w * 0.18, y: centerY + h * 0.20),
            leftLegEnd: CGPoint(x: centerX - w * 0.10, y: centerY + h * 0.46 - heelLift),
            rightLegEnd: CGPoint(x: centerX + w * 0.10, y: centerY + h * 0.46 - heelLift),
            activeLeftArm: false,
            activeRightArm: false,
            activeLeftLeg: true,
            activeRightLeg: true,
            w: w
        )
    }

    @ViewBuilder
    private func deepSquatFigure(w: CGFloat, h: CGFloat, centerX: CGFloat, activeIndex: Int) -> some View {
        let squatAmount: CGFloat = {
            switch activeIndex {
            case 0: return 0.0
            case 1: return 0.55
            case 2: return 0.72
            default: return 0.30
            }
        }()

        let torsoTop = CGPoint(x: centerX + squatAmount * w * 0.04, y: h * (0.24 + squatAmount * 0.10))
        let torsoBottom = CGPoint(x: centerX, y: h * (0.50 + squatAmount * 0.12))
        let headCenter = CGPoint(x: torsoTop.x, y: torsoTop.y - h * 0.10)
        let armY = torsoTop.y + h * 0.10
        let kneeY = torsoBottom.y + h * (0.12 + squatAmount * 0.06)
        let ankleY = h * 0.88

        basicStickFigure(
            headCenter: headCenter,
            torsoTop: torsoTop,
            torsoBottom: torsoBottom,
            leftArmEnd: CGPoint(x: torsoTop.x - w * 0.16, y: armY),
            rightArmEnd: CGPoint(x: torsoTop.x + w * 0.16, y: armY),
            leftLegEnd: CGPoint(x: centerX - w * 0.15, y: ankleY),
            rightLegEnd: CGPoint(x: centerX + w * 0.15, y: ankleY),
            kneeY: kneeY,
            activeLeftArm: false,
            activeRightArm: false,
            activeLeftLeg: true,
            activeRightLeg: true,
            w: w
        )
    }

    @ViewBuilder
    private func activeStraightLegRaiseFigure(
        w: CGFloat,
        h: CGFloat,
        centerX: CGFloat,
        activeIndex: Int,
        activeSide: String?
    ) -> some View {
        let side = activeSide?.lowercased() == "left" ? ExerciseSide.left : ExerciseSide.right
        let torsoTop = CGPoint(x: centerX - w * 0.14, y: h * 0.56)
        let torsoBottom = CGPoint(x: centerX + w * 0.10, y: h * 0.56)
        let headCenter = CGPoint(x: centerX - w * 0.22, y: h * 0.56)

        let liftProgress: CGFloat = {
            switch activeIndex {
            case 0: return 0.0
            case 1: return 0.55
            case 2: return 0.78
            default: return 0.24
            }
        }()

        let supportLegEnd = CGPoint(x: centerX + w * 0.22, y: h * 0.80)
        let workingLegEnd = CGPoint(
            x: centerX + (side == .left ? -w * 0.04 : w * 0.14),
            y: h * (0.80 - liftProgress * 0.42)
        )

        ZStack {
            Path { path in
                path.move(to: CGPoint(x: centerX - w * 0.26, y: h * 0.56))
                path.addLine(to: CGPoint(x: centerX + w * 0.16, y: h * 0.56))
            }
            .stroke(Color.purple, lineWidth: 4)

            Circle()
                .stroke(Color.purple, lineWidth: 4)
                .frame(width: w * 0.12, height: w * 0.12)
                .position(headCenter)

            Path { path in
                path.move(to: torsoTop)
                path.addLine(to: torsoBottom)
            }
            .stroke(Color.purple, lineWidth: 4)

            Path { path in
                path.move(to: CGPoint(x: centerX - w * 0.06, y: h * 0.56))
                path.addLine(to: CGPoint(x: centerX - w * 0.14, y: h * 0.76))
                path.move(to: CGPoint(x: centerX + w * 0.06, y: h * 0.56))
                path.addLine(to: supportLegEnd)
            }
            .stroke(Color.purple, lineWidth: 4)

            Path { path in
                if side == .left {
                    path.move(to: CGPoint(x: centerX - w * 0.06, y: h * 0.56))
                    path.addLine(to: workingLegEnd)
                } else {
                    path.move(to: CGPoint(x: centerX + w * 0.06, y: h * 0.56))
                    path.addLine(to: workingLegEnd)
                }
            }
            .stroke(Color.green, style: StrokeStyle(lineWidth: 6, lineCap: .round))
        }
    }

    @ViewBuilder
    private func basicStickFigure(
        headCenter: CGPoint,
        torsoTop: CGPoint,
        torsoBottom: CGPoint,
        leftArmEnd: CGPoint,
        rightArmEnd: CGPoint,
        leftLegEnd: CGPoint,
        rightLegEnd: CGPoint,
        kneeY: CGFloat? = nil,
        activeLeftArm: Bool,
        activeRightArm: Bool,
        activeLeftLeg: Bool,
        activeRightLeg: Bool,
        w: CGFloat
    ) -> some View {
        let shoulderY = torsoTop.y + (torsoBottom.y - torsoTop.y) * 0.12
        let hipX = torsoBottom.x
        let defaultKneeY = kneeY ?? (torsoBottom.y + (leftLegEnd.y - torsoBottom.y) * 0.45)
        let leftKnee = CGPoint(x: (hipX + leftLegEnd.x) * 0.5, y: defaultKneeY)
        let rightKnee = CGPoint(x: (hipX + rightLegEnd.x) * 0.5, y: defaultKneeY)

        ZStack {
            Path { path in
                path.move(to: torsoTop)
                path.addLine(to: torsoBottom)
            }
            .stroke(Color.purple, lineWidth: 4)

            Path { path in
                path.move(to: CGPoint(x: torsoTop.x, y: shoulderY))
                path.addLine(to: leftArmEnd)
            }
            .stroke(activeLeftArm ? Color.green : Color.purple, style: StrokeStyle(lineWidth: activeLeftArm ? 6 : 4, lineCap: .round))

            Path { path in
                path.move(to: CGPoint(x: torsoTop.x, y: shoulderY))
                path.addLine(to: rightArmEnd)
            }
            .stroke(activeRightArm ? Color.green : Color.purple, style: StrokeStyle(lineWidth: activeRightArm ? 6 : 4, lineCap: .round))

            Path { path in
                path.move(to: torsoBottom)
                path.addLine(to: leftKnee)
                path.addLine(to: leftLegEnd)
            }
            .stroke(activeLeftLeg ? Color.green : Color.purple, style: StrokeStyle(lineWidth: activeLeftLeg ? 6 : 4, lineCap: .round))

            Path { path in
                path.move(to: torsoBottom)
                path.addLine(to: rightKnee)
                path.addLine(to: rightLegEnd)
            }
            .stroke(activeRightLeg ? Color.green : Color.purple, style: StrokeStyle(lineWidth: activeRightLeg ? 6 : 4, lineCap: .round))

            Circle()
                .stroke(Color.purple, lineWidth: 4)
                .frame(width: w * 0.13, height: w * 0.13)
                .position(headCenter)
        }
    }
}
