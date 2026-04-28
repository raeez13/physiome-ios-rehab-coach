//
//  CoachAvatarController.swift
//  PhysioMe.
//
//  Created by Codex on 24/04/2026.
//

import Foundation
import RealityKit
import simd
import UIKit

// RealityKit controller for the coach demo. It prefers bundled animated assets,
// but keeps a procedural fallback so the session still has a visual guide if an
// avatar file or animation clip is missing.
enum CoachAvatarPlaybackMode: Equatable {
    case playing
    case paused
    case stopped
}

enum CoachAvatarRenderState: Equatable {
    case unsupported
    case loading
    case ready
    case failed(String)

    var overlayMessage: String? {
        switch self {
        case .unsupported, .ready:
            return nil
        case .loading:
            return "Loading coach..."
        case let .failed(message):
            return message
        }
    }
}

struct CoachAvatarAssetCandidate: Equatable {
    let resourceName: String
    let resourceExtension: String
    let preferredAnimationNames: [String]
    let bundleSubdirectory: String?
}

struct CoachAvatarDescriptor: Equatable {
    let resourceLabel: String
    let assetCandidates: [CoachAvatarAssetCandidate]
    let scale: SIMD3<Float>
    let position: SIMD3<Float>
    let rotation: SIMD3<Float>
    let proceduralFallback: CoachAvatarProceduralScene?
}

private struct CoachAnimationClip {
    let name: String
    let owner: Entity
    let resource: AnimationResource
}

private struct LoadedCoachAsset {
    let entity: Entity
    let selectedClip: CoachAnimationClip?
    let availableAnimationNames: [String]
    let matchedCandidate: CoachAvatarAssetCandidate
}

enum CoachAvatarProceduralScene: Equatable {
    case shoulderAbduction(side: ExerciseSide)
}

private struct ProceduralCoachRig {
    let root: Entity
    let animatedShoulderPivot: Entity
    let animatedForearmPivot: Entity
    let selectedAnimationName: String
    let side: ExerciseSide
}

private struct LoadedProceduralCoachScene {
    let entity: Entity
    let rig: ProceduralCoachRig
    let availableAnimationNames: [String]
    let selectedAnimationName: String
}

enum CoachAvatarCatalog {
    private static let sharedCoachAssetBaseName = "physiome_coach_avatar"
    private static let resourceSubdirectory = "CoachAssets"

    static func descriptor(for exercise: Exercise, preferredSide: ExerciseSide?) -> CoachAvatarDescriptor? {
        switch exercise {
        case .deepSquat:
            return CoachAvatarDescriptor(
                resourceLabel: "Deep Squat",
                assetCandidates: assetCandidates(
                    sharedClipNames: ["deep_squat", "DeepSquat", "deepSquat", "squat", "Squat", "deep squat"],
                    dedicatedAssetBaseNames: ["deep_squat_coach", "deep_squat"]
                ),
                scale: SIMD3(repeating: 0.95),
                position: SIMD3(0, -0.95, -2.0),
                rotation: .zero,
                proceduralFallback: nil
            )

        case .activeStraightLegRaise:
            let sideClipNames: [String] = {
                switch preferredSide {
                case .left:
                    return [
                        "active_straight_leg_raise_left",
                        "ActiveStraightLegRaiseLeft",
                        "aslr_left",
                        "active_straight_leg_raise"
                    ]
                case .right:
                    return [
                        "active_straight_leg_raise_right",
                        "ActiveStraightLegRaiseRight",
                        "aslr_right",
                        "active_straight_leg_raise"
                    ]
                case .none:
                    return [
                        "active_straight_leg_raise",
                        "ActiveStraightLegRaise",
                        "aslr",
                        "active_straight_leg_raise_left",
                        "active_straight_leg_raise_right"
                    ]
                }
            }()

            let dedicatedNames: [String] = {
                switch preferredSide {
                case .left:
                    return ["active_straight_leg_raise_left_coach", "active_straight_leg_raise_left", "active_straight_leg_raise_coach"]
                case .right:
                    return ["active_straight_leg_raise_right_coach", "active_straight_leg_raise_right", "active_straight_leg_raise_coach"]
                case .none:
                    return ["active_straight_leg_raise_coach", "active_straight_leg_raise"]
                }
            }()

            return CoachAvatarDescriptor(
                resourceLabel: preferredSide.map { "ASLR \($0.displayName)" } ?? "Active Straight Leg Raise",
                assetCandidates: assetCandidates(
                    sharedClipNames: sideClipNames,
                    dedicatedAssetBaseNames: dedicatedNames
                ),
                scale: SIMD3(repeating: 0.92),
                position: SIMD3(0, -0.8, -2.05),
                rotation: .zero,
                proceduralFallback: nil
            )

        case .shoulderRaise:
            let side = preferredSide ?? .right
            let sharedClipNames: [String] = {
                switch side {
                case .left:
                    return [
                        "shoulder_raise_left",
                        "shoulder_abduction_left",
                        "arm_raise_left",
                        "shoulder_raise",
                        "shoulder_abduction",
                        "arm_raise"
                    ]
                case .right:
                    return [
                        "shoulder_raise_right",
                        "shoulder_abduction_right",
                        "arm_raise_right",
                        "shoulder_raise",
                        "shoulder_abduction",
                        "arm_raise"
                    ]
                }
            }()

            return CoachAvatarDescriptor(
                resourceLabel: side == .left ? "Shoulder Raise Left" : "Shoulder Raise",
                assetCandidates: assetCandidates(
                    sharedClipNames: sharedClipNames,
                    dedicatedAssetBaseNames: [
                        "shoulder_raise_coach",
                        "shoulder_raise",
                        "arm_raise_coach",
                        "arm_raise",
                        "shoulder_abduction_coach",
                        "shoulder_abduction"
                    ]
                ),
                scale: SIMD3(repeating: 1.18),
                position: SIMD3(0, -1.12, -1.80),
                rotation: .zero,
                proceduralFallback: .shoulderAbduction(side: side)
            )

        case .sitToStand, .heelRaise:
            return nil
        }
    }

    private static func assetCandidates(
        sharedClipNames: [String],
        dedicatedAssetBaseNames: [String]
    ) -> [CoachAvatarAssetCandidate] {
        let shared = resourceVariants(
            for: sharedCoachAssetBaseName,
            preferredAnimationNames: sharedClipNames
        )
        let dedicated = dedicatedAssetBaseNames.flatMap {
            resourceVariants(for: $0, preferredAnimationNames: [])
        }
        return shared + dedicated
    }

    private static func resourceVariants(
        for baseName: String,
        preferredAnimationNames: [String]
    ) -> [CoachAvatarAssetCandidate] {
        [
            CoachAvatarAssetCandidate(
                resourceName: baseName,
                resourceExtension: "usdz",
                preferredAnimationNames: preferredAnimationNames,
                bundleSubdirectory: resourceSubdirectory
            ),
            CoachAvatarAssetCandidate(
                resourceName: baseName,
                resourceExtension: "reality",
                preferredAnimationNames: preferredAnimationNames,
                bundleSubdirectory: resourceSubdirectory
            ),
            CoachAvatarAssetCandidate(
                resourceName: baseName,
                resourceExtension: "usdz",
                preferredAnimationNames: preferredAnimationNames,
                bundleSubdirectory: nil
            ),
            CoachAvatarAssetCandidate(
                resourceName: baseName,
                resourceExtension: "reality",
                preferredAnimationNames: preferredAnimationNames,
                bundleSubdirectory: nil
            )
        ]
    }
}

@MainActor
final class CoachAvatarController: ObservableObject {
    @Published private(set) var renderState: CoachAvatarRenderState = .unsupported
    @Published private(set) var selectedAnimationName: String?
    @Published private(set) var availableAnimationNames: [String] = []

    let anchorEntity = AnchorEntity(world: .zero)

    private let sceneRoot = Entity()
    private var currentEntity: Entity?
    private var currentClip: CoachAnimationClip?
    private var playbackController: AnimationPlaybackController?
    private var proceduralRig: ProceduralCoachRig?
    private var proceduralAnimationTask: Task<Void, Never>?
    private var proceduralElapsedTime: TimeInterval = 0
    private var lastProceduralTimestamp: TimeInterval?
    private var requestedPlaybackMode: CoachAvatarPlaybackMode = .stopped
    private var currentDescriptor: CoachAvatarDescriptor?
    private var loadTask: Task<Void, Never>?
    private var hasLoggedMissingClipForCurrentAsset = false

    init() {
        anchorEntity.addChild(sceneRoot)
    }

    deinit {
        loadTask?.cancel()
    }

    func update(
        exercise: Exercise,
        preferredSide: ExerciseSide?,
        playbackMode: CoachAvatarPlaybackMode
    ) {
        requestedPlaybackMode = playbackMode

        guard let descriptor = CoachAvatarCatalog.descriptor(for: exercise, preferredSide: preferredSide) else {
            if currentDescriptor != nil {
                stopAndClearScene()
            }
            currentDescriptor = nil
            renderState = .unsupported
            selectedAnimationName = nil
            availableAnimationNames = []
            debugLog("No coach mapping configured for \(exercise.displayName). Falling back to static reference.")
            return
        }

        if descriptor != currentDescriptor {
            currentDescriptor = descriptor
            load(descriptor: descriptor)
        } else {
            applyPlaybackMode(playbackMode)
        }
    }

    func prepareForReuse() {
        requestedPlaybackMode = .stopped
        loadTask?.cancel()
        stopAndClearScene()
        currentDescriptor = nil
        renderState = .unsupported
        selectedAnimationName = nil
        availableAnimationNames = []
    }

    private func load(descriptor: CoachAvatarDescriptor) {
        loadTask?.cancel()
        stopAndClearScene()
        renderState = .loading
        selectedAnimationName = nil
        availableAnimationNames = []
        hasLoggedMissingClipForCurrentAsset = false

        debugLog("Loading coach asset for \(descriptor.resourceLabel)")

        loadTask = Task { [weak self] in
            guard let self else { return }

            do {
                if let loadedAsset = try await self.loadAsset(for: descriptor) {
                    guard !Task.isCancelled else { return }
                    self.install(loadedAsset, descriptor: descriptor)
                    self.applyPlaybackMode(self.requestedPlaybackMode)
                    return
                }

                if let proceduralScene = self.buildProceduralScene(for: descriptor) {
                    guard !Task.isCancelled else { return }
                    self.install(proceduralScene, descriptor: descriptor)
                    self.applyPlaybackMode(self.requestedPlaybackMode)
                    return
                }

                throw NSError(
                    domain: "CoachAvatarController",
                    code: 404,
                    userInfo: [NSLocalizedDescriptionKey: "No coach asset or procedural fallback is available."]
                )
            } catch {
                guard !Task.isCancelled else { return }
                self.renderState = .failed("Coach unavailable.")
                self.selectedAnimationName = nil
                self.availableAnimationNames = []
                self.debugLog("Coach load failed: \(error.localizedDescription)")
            }
        }
    }

    private func loadAsset(for descriptor: CoachAvatarDescriptor) async throws -> LoadedCoachAsset? {
        let bundle = Bundle.main
        var cliplessFallback: LoadedCoachAsset?
        var loadedAnyResource = false

        for candidate in descriptor.assetCandidates {
            guard let url = resourceURL(for: candidate, in: bundle) else {
                continue
            }

            debugLog("Attempting coach resource \(url.lastPathComponent)")
            loadedAnyResource = true

            do {
                let entity = try await loadEntity(from: url)
                let clips = collectAnimationClips(from: entity)
                let animationNames = clips.map(\.name)
                debugLog("Loaded coach asset \(url.lastPathComponent)")
                debugLog("Available coach animations: \(animationNames.isEmpty ? "none" : animationNames.joined(separator: ", "))")

                let selectedClip = selectClip(
                    from: clips,
                    preferredNames: candidate.preferredAnimationNames
                )

                if selectedClip == nil && !candidate.preferredAnimationNames.isEmpty {
                    debugLog("Missing preferred animation for \(descriptor.resourceLabel). Falling back to first available clip if possible.")
                }

                let loadedAsset = LoadedCoachAsset(
                    entity: entity,
                    selectedClip: selectedClip,
                    availableAnimationNames: animationNames,
                    matchedCandidate: candidate
                )

                if selectedClip != nil {
                    return loadedAsset
                }

                if cliplessFallback == nil {
                    cliplessFallback = loadedAsset
                }
            } catch {
                debugLog("Failed to load \(url.lastPathComponent): \(error.localizedDescription)")
            }
        }

        if let cliplessFallback {
            if descriptor.proceduralFallback != nil {
                debugLog("Coach asset loaded without a usable clip for \(descriptor.resourceLabel). Falling back to procedural demo.")
                return nil
            }

            debugLog("Coach asset loaded without a usable clip for \(descriptor.resourceLabel). Using fallback UI.")
            return cliplessFallback
        }

        if !loadedAnyResource {
            debugLog("No coach asset files found for \(descriptor.resourceLabel).")
            return nil
        }

        throw NSError(
            domain: "CoachAvatarController",
            code: 404,
            userInfo: [NSLocalizedDescriptionKey: "No coach asset could be loaded."]
        )
    }

    private func loadEntity(from url: URL) async throws -> Entity {
        try await Entity(contentsOf: url)
    }

    private func install(_ asset: LoadedCoachAsset, descriptor: CoachAvatarDescriptor) {
        stopAndClearScene()
        hasLoggedMissingClipForCurrentAsset = false

        asset.entity.position = descriptor.position
        asset.entity.scale = descriptor.scale
        asset.entity.orientation = rotationQuaternion(for: descriptor.rotation)

        currentEntity = asset.entity
        currentClip = asset.selectedClip
        availableAnimationNames = asset.availableAnimationNames
        selectedAnimationName = asset.selectedClip?.name

        sceneRoot.addChild(asset.entity)

        if asset.selectedClip != nil {
            renderState = .ready
            debugLog(
                "Coach ready. Resource: \(asset.matchedCandidate.resourceName).\(asset.matchedCandidate.resourceExtension), clip: \(asset.selectedClip?.name ?? "first")"
            )
        } else {
            renderState = .failed("Coach animation unavailable.")
            debugLog("Coach asset loaded but no animation clips were available.")
        }
    }

    private func install(_ proceduralScene: LoadedProceduralCoachScene, descriptor: CoachAvatarDescriptor) {
        stopAndClearScene()
        hasLoggedMissingClipForCurrentAsset = false

        proceduralScene.entity.position = descriptor.position
        proceduralScene.entity.scale = descriptor.scale
        proceduralScene.entity.orientation = rotationQuaternion(for: descriptor.rotation)

        currentEntity = proceduralScene.entity
        proceduralRig = proceduralScene.rig
        availableAnimationNames = proceduralScene.availableAnimationNames
        selectedAnimationName = proceduralScene.selectedAnimationName
        proceduralElapsedTime = 0
        lastProceduralTimestamp = nil

        sceneRoot.addChild(proceduralScene.entity)
        renderState = .ready
        debugLog("Coach ready. Using procedural demo: \(proceduralScene.selectedAnimationName)")
    }

    private func applyPlaybackMode(_ mode: CoachAvatarPlaybackMode) {
        requestedPlaybackMode = mode

        if proceduralRig != nil {
            applyProceduralPlaybackMode(mode)
            return
        }

        switch mode {
        case .playing:
            if let playbackController {
                playbackController.resume()
                debugLog("Coach animation resumed.")
            } else {
                startSelectedAnimation(startsPaused: false)
            }

        case .paused:
            if let playbackController {
                playbackController.pause()
                debugLog("Coach animation paused.")
            } else {
                startSelectedAnimation(startsPaused: true)
            }

        case .stopped:
            playbackController?.stop()
            playbackController = nil
            debugLog("Coach animation stopped.")
        }
    }

    private func applyProceduralPlaybackMode(_ mode: CoachAvatarPlaybackMode) {
        switch mode {
        case .playing:
            startProceduralAnimationIfNeeded()
            debugLog("Coach procedural animation resumed.")
        case .paused:
            lastProceduralTimestamp = nil
            debugLog("Coach procedural animation paused.")
        case .stopped:
            stopProceduralAnimation(resetPose: true)
            debugLog("Coach procedural animation stopped.")
        }
    }

    private func startSelectedAnimation(startsPaused: Bool) {
        guard let clip = currentClip else {
            if renderState == .loading || renderState == .unsupported { return }
            renderState = .failed("Coach animation unavailable.")
            if !hasLoggedMissingClipForCurrentAsset {
                hasLoggedMissingClipForCurrentAsset = true
                let available = availableAnimationNames.isEmpty ? "none" : availableAnimationNames.joined(separator: ", ")
                debugLog("Coach playback requested but no animation clip is selected. Available clips: \(available)")
            }
            return
        }

        hasLoggedMissingClipForCurrentAsset = false
        playbackController?.stop()
        playbackController = clip.owner.playAnimation(
            clip.resource.repeat(),
            transitionDuration: 0.2,
            startsPaused: startsPaused
        )
        debugLog("Coach animation started: \(clip.name)\(startsPaused ? " (paused)" : "")")
    }

    private func stopAndClearScene() {
        playbackController?.stop()
        playbackController = nil
        stopProceduralAnimation(resetPose: false)
        currentEntity?.removeFromParent()
        currentEntity = nil
        currentClip = nil
        proceduralRig = nil
        hasLoggedMissingClipForCurrentAsset = false
    }

    private func startProceduralAnimationIfNeeded() {
        guard proceduralRig != nil else { return }
        if proceduralAnimationTask != nil {
            return
        }

        lastProceduralTimestamp = nil
        proceduralAnimationTask = Task { [weak self] in
            guard let self else { return }

            while !Task.isCancelled {
                if self.requestedPlaybackMode == .playing, self.proceduralRig != nil {
                    let now = CACurrentMediaTime()
                    let delta = max(0, min(0.05, now - (self.lastProceduralTimestamp ?? now)))
                    self.lastProceduralTimestamp = now
                    self.proceduralElapsedTime += delta
                    self.updateProceduralPose()
                } else {
                    self.lastProceduralTimestamp = nil
                }

                try? await Task.sleep(nanoseconds: 16_666_667)
            }
        }
    }

    private func stopProceduralAnimation(resetPose: Bool) {
        proceduralAnimationTask?.cancel()
        proceduralAnimationTask = nil
        lastProceduralTimestamp = nil

        if resetPose {
            proceduralElapsedTime = 0
            updateProceduralPose()
        }
    }

    private func updateProceduralPose() {
        guard let rig = proceduralRig else { return }

        let raiseDuration = 2.0
        let holdDuration = 0.8
        let lowerDuration = 2.0
        let settleDuration = 0.5
        let totalDuration = raiseDuration + holdDuration + lowerDuration + settleDuration
        let cycleTime = proceduralElapsedTime.truncatingRemainder(dividingBy: totalDuration)

        let shoulderProgress: Double
        switch cycleTime {
        case ..<raiseDuration:
            shoulderProgress = easeInOutSine(cycleTime / raiseDuration)
        case ..<(raiseDuration + holdDuration):
            shoulderProgress = 1
        case ..<(raiseDuration + holdDuration + lowerDuration):
            let lowerTime = (cycleTime - raiseDuration - holdDuration) / lowerDuration
            shoulderProgress = 1 - easeInOutSine(lowerTime)
        default:
            shoulderProgress = 0
        }

        let sideSign: Float = rig.side == .left ? -1 : 1
        let maxShoulderAngle = Float.pi * 0.94
        let shoulderAngle = sideSign * maxShoulderAngle * Float(shoulderProgress)
        let forearmAngle = sideSign * 0.03 * Float(shoulderProgress)

        rig.animatedShoulderPivot.orientation = simd_quatf(angle: shoulderAngle, axis: SIMD3<Float>(0, 0, 1))
        rig.animatedForearmPivot.orientation = simd_quatf(angle: forearmAngle, axis: SIMD3<Float>(0, 0, 1))
    }

    private func easeInOutSine(_ value: Double) -> Double {
        0.5 - (cos(Double.pi * value) * 0.5)
    }

    private func buildProceduralScene(for descriptor: CoachAvatarDescriptor) -> LoadedProceduralCoachScene? {
        guard let proceduralFallback = descriptor.proceduralFallback else {
            return nil
        }

        switch proceduralFallback {
        case let .shoulderAbduction(side):
            let rig = makeShoulderAbductionRig(side: side)
            return LoadedProceduralCoachScene(
                entity: rig.root,
                rig: rig,
                availableAnimationNames: [rig.selectedAnimationName],
                selectedAnimationName: rig.selectedAnimationName
            )
        }
    }

    private func makeShoulderAbductionRig(side: ExerciseSide) -> ProceduralCoachRig {
        let root = Entity()
        root.name = "procedural_shoulder_raise_root"

        let torsoMaterial = SimpleMaterial(color: UIColor(red: 0.60, green: 0.70, blue: 0.80, alpha: 1.0), isMetallic: false)
        let limbMaterial = SimpleMaterial(color: UIColor(red: 0.79, green: 0.84, blue: 0.90, alpha: 1.0), isMetallic: false)
        let accentMaterial = SimpleMaterial(color: UIColor(red: 0.42, green: 0.56, blue: 0.69, alpha: 1.0), isMetallic: false)
        let shadowMaterial = SimpleMaterial(color: UIColor(red: 0.16, green: 0.20, blue: 0.27, alpha: 0.20), isMetallic: false)

        let shadow = ModelEntity(mesh: .generateSphere(radius: 0.46), materials: [shadowMaterial])
        shadow.scale = SIMD3<Float>(1.34, 0.05, 0.88)
        shadow.position = SIMD3<Float>(0, -1.20, -0.12)
        root.addChild(shadow)

        let pelvis = ModelEntity(mesh: .generateBox(size: SIMD3<Float>(0.38, 0.18, 0.22), cornerRadius: 0.06), materials: [accentMaterial])
        pelvis.position = SIMD3<Float>(0, -0.50, 0)
        root.addChild(pelvis)

        let torso = ModelEntity(
            mesh: .generateBox(size: SIMD3<Float>(0.34, 0.82, 0.22), cornerRadius: 0.10),
            materials: [torsoMaterial]
        )
        torso.position = SIMD3<Float>(0, -0.02, 0)
        root.addChild(torso)

        let head = ModelEntity(mesh: .generateSphere(radius: 0.17), materials: [limbMaterial])
        head.position = SIMD3<Float>(0, 0.62, 0)
        root.addChild(head)

        let neck = ModelEntity(
            mesh: .generateBox(size: SIMD3<Float>(0.08, 0.10, 0.08), cornerRadius: 0.03),
            materials: [limbMaterial]
        )
        neck.position = SIMD3<Float>(0, 0.43, 0)
        root.addChild(neck)

        let leftArmRig = makeArmRig(side: .left, shoulderMaterial: limbMaterial, forearmMaterial: limbMaterial)
        leftArmRig.shoulderPivot.position = SIMD3<Float>(-0.24, 0.24, 0)
        root.addChild(leftArmRig.shoulderPivot)

        let rightArmRig = makeArmRig(side: .right, shoulderMaterial: limbMaterial, forearmMaterial: limbMaterial)
        rightArmRig.shoulderPivot.position = SIMD3<Float>(0.24, 0.24, 0)
        root.addChild(rightArmRig.shoulderPivot)

        let leftLeg = makeLegEntity(material: limbMaterial)
        leftLeg.position = SIMD3<Float>(-0.11, -0.93, 0)
        root.addChild(leftLeg)

        let rightLeg = makeLegEntity(material: limbMaterial)
        rightLeg.position = SIMD3<Float>(0.11, -0.93, 0)
        root.addChild(rightLeg)

        let animatedRig = side == .left ? leftArmRig : rightArmRig
        let staticRig = side == .left ? rightArmRig : leftArmRig
        staticRig.forearmPivot.orientation = simd_quatf(angle: 0.01, axis: SIMD3<Float>(0, 0, 1))

        let clipName = side == .left ? "procedural_shoulder_abduction_left" : "procedural_shoulder_abduction_right"
        return ProceduralCoachRig(
            root: root,
            animatedShoulderPivot: animatedRig.shoulderPivot,
            animatedForearmPivot: animatedRig.forearmPivot,
            selectedAnimationName: clipName,
            side: side
        )
    }

    private struct ArmRig {
        let shoulderPivot: Entity
        let forearmPivot: Entity
    }

    private func makeArmRig(
        side: ExerciseSide,
        shoulderMaterial: SimpleMaterial,
        forearmMaterial: SimpleMaterial
    ) -> ArmRig {
        let shoulderPivot = Entity()

        let upperArm = ModelEntity(
            mesh: .generateBox(size: SIMD3<Float>(0.10, 0.38, 0.10), cornerRadius: 0.05),
            materials: [shoulderMaterial]
        )
        upperArm.position = SIMD3<Float>(0, -0.19, 0)
        shoulderPivot.addChild(upperArm)

        let elbowPivot = Entity()
        elbowPivot.position = SIMD3<Float>(0, -0.38, 0)
        shoulderPivot.addChild(elbowPivot)

        let forearm = ModelEntity(
            mesh: .generateBox(size: SIMD3<Float>(0.09, 0.36, 0.09), cornerRadius: 0.045),
            materials: [forearmMaterial]
        )
        forearm.position = SIMD3<Float>(0, -0.18, 0)
        elbowPivot.addChild(forearm)

        let hand = ModelEntity(mesh: .generateSphere(radius: 0.05), materials: [forearmMaterial])
        hand.position = SIMD3<Float>(0, -0.37, 0)
        elbowPivot.addChild(hand)

        let restingAngle: Float = side == .left ? -0.02 : 0.02
        shoulderPivot.orientation = simd_quatf(angle: restingAngle, axis: SIMD3<Float>(0, 0, 1))

        return ArmRig(shoulderPivot: shoulderPivot, forearmPivot: elbowPivot)
    }

    private func makeLegEntity(material: SimpleMaterial) -> Entity {
        let legRoot = Entity()

        let thigh = ModelEntity(
            mesh: .generateBox(size: SIMD3<Float>(0.12, 0.45, 0.12), cornerRadius: 0.06),
            materials: [material]
        )
        thigh.position = SIMD3<Float>(0, 0.20, 0)
        legRoot.addChild(thigh)

        let shin = ModelEntity(
            mesh: .generateBox(size: SIMD3<Float>(0.11, 0.42, 0.11), cornerRadius: 0.055),
            materials: [material]
        )
        shin.position = SIMD3<Float>(0, -0.18, 0)
        legRoot.addChild(shin)

        let foot = ModelEntity(mesh: .generateBox(size: SIMD3<Float>(0.18, 0.04, 0.30), cornerRadius: 0.02), materials: [material])
        foot.position = SIMD3<Float>(0, -0.43, 0.06)
        legRoot.addChild(foot)

        return legRoot
    }

    private func selectClip(
        from clips: [CoachAnimationClip],
        preferredNames: [String]
    ) -> CoachAnimationClip? {
        guard !clips.isEmpty else { return nil }
        guard !preferredNames.isEmpty else { return clips.first }

        let normalizedPreferred = preferredNames.map(normalizeAnimationName(_:))

        if let exactMatch = clips.first(where: { clip in
            normalizedPreferred.contains(normalizeAnimationName(clip.name))
        }) {
            return exactMatch
        }

        if let containsMatch = clips.first(where: { clip in
            let normalizedClip = normalizeAnimationName(clip.name)
            return normalizedPreferred.contains { normalizedClip.contains($0) || $0.contains(normalizedClip) }
        }) {
            return containsMatch
        }

        return clips.first
    }

    private func collectAnimationClips(from entity: Entity) -> [CoachAnimationClip] {
        var clips = entity.availableAnimations.enumerated().map { index, resource in
            CoachAnimationClip(
                name: resource.name ?? "animation_\(index + 1)",
                owner: entity,
                resource: resource
            )
        }

        for child in entity.children {
            clips.append(contentsOf: collectAnimationClips(from: child))
        }

        return clips
    }

    private func resourceURL(
        for candidate: CoachAvatarAssetCandidate,
        in bundle: Bundle
    ) -> URL? {
        if let bundleSubdirectory = candidate.bundleSubdirectory,
           let url = bundle.url(
                forResource: candidate.resourceName,
                withExtension: candidate.resourceExtension,
                subdirectory: bundleSubdirectory
           ) {
            return url
        }

        return bundle.url(
            forResource: candidate.resourceName,
            withExtension: candidate.resourceExtension
        )
    }

    private func resourceDisplayName(for candidate: CoachAvatarAssetCandidate) -> String {
        let fileName = "\(candidate.resourceName).\(candidate.resourceExtension)"
        if let bundleSubdirectory = candidate.bundleSubdirectory {
            return "\(bundleSubdirectory)/\(fileName)"
        }
        return fileName
    }

    private func normalizeAnimationName(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
            .lowercased()
    }

    private func rotationQuaternion(for eulerAngles: SIMD3<Float>) -> simd_quatf {
        let pitch = simd_quatf(angle: eulerAngles.x, axis: SIMD3<Float>(1, 0, 0))
        let yaw = simd_quatf(angle: eulerAngles.y, axis: SIMD3<Float>(0, 1, 0))
        let roll = simd_quatf(angle: eulerAngles.z, axis: SIMD3<Float>(0, 0, 1))
        return yaw * pitch * roll
    }

    private func debugLog(_ message: String) {
#if DEBUG
        print("[CoachAvatar] \(message)")
#endif
    }
}
