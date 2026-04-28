//
//  CoachAvatarView.swift
//  PhysioMe.
//
//  Created by Codex on 24/04/2026.
//

import SwiftUI
import RealityKit

// SwiftUI wrapper around the RealityKit coach controller. The session view owns
// the exercise state; this view only synchronizes avatar loading/playback.
struct CoachAvatarView<FallbackContent: View>: View {
    let exercise: Exercise
    let preferredSide: ExerciseSide?
    let isSessionActive: Bool
    let isPaused: Bool
    private let fallbackContent: FallbackContent

    @StateObject private var controller = CoachAvatarController()

    init(
        exercise: Exercise,
        preferredSide: ExerciseSide?,
        isSessionActive: Bool,
        isPaused: Bool,
        @ViewBuilder fallback: () -> FallbackContent
    ) {
        self.exercise = exercise
        self.preferredSide = preferredSide
        self.isSessionActive = isSessionActive
        self.isPaused = isPaused
        self.fallbackContent = fallback()
    }

    var body: some View {
        ZStack {
            if controller.renderState != .ready {
                fallbackContent
                    .opacity(controller.renderState == .loading ? 0.42 : 1)
                    .transition(.opacity)
            }

            CoachAvatarRealityKitView(controller: controller)
                .opacity(controller.renderState == .ready ? 1 : 0.001)

            coachStatusOverlay
        }
        .animation(.easeInOut(duration: 0.22), value: controller.renderState)
        .onAppear(perform: syncController)
        .onChange(of: requestKey) { _, _ in
            syncController()
        }
        .onDisappear {
            controller.prepareForReuse()
        }
    }

    @ViewBuilder
    private var coachStatusOverlay: some View {
        switch controller.renderState {
        case .unsupported:
            EmptyView()

        case .loading:
            VStack(spacing: 12) {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(.white)
                Text("Loading coach...")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .background(Color.black.opacity(0.58), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

        case let .failed(message):
            VStack(spacing: 8) {
                Image(systemName: "figure.stand.line.dotted.figure.stand")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)

                Text(message)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .background(Color.black.opacity(0.62), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)

        case .ready:
            EmptyView()
        }
    }

    private var requestKey: String {
        [
            exercise.eventId,
            preferredSide?.rawValue ?? "none",
            isSessionActive ? "active" : "inactive",
            isPaused ? "paused" : "running"
        ].joined(separator: "|")
    }

    private var playbackMode: CoachAvatarPlaybackMode {
        if !isSessionActive {
            return .stopped
        }
        return isPaused ? .paused : .playing
    }

    private func syncController() {
        controller.update(
            exercise: exercise,
            preferredSide: preferredSide,
            playbackMode: playbackMode
        )
    }
}

private struct CoachAvatarRealityKitView: UIViewRepresentable {
    @ObservedObject var controller: CoachAvatarController

    func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        view.backgroundColor = .clear
        view.isOpaque = false
        view.isUserInteractionEnabled = false
        view.scene.anchors.append(controller.anchorEntity)
        return view
    }

    func updateUIView(_ uiView: ARView, context: Context) {}

    static func dismantleUIView(_ uiView: ARView, coordinator: ()) {
        uiView.scene.anchors.removeAll()
    }
}
