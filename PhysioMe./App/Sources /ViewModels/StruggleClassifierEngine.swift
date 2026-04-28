//
//  StruggleClassifierEngine.swift
//  PhysioMe.
//

import Foundation
import CoreML
#if DEBUG
import QuartzCore
#endif

#if DEBUG
struct StruggleClassifierDebugSnapshot {
    let forceUnsafe: Bool
    let forceStruggle: Bool
    let inferenceTickCount: Int
    let lastInferenceAgeSeconds: TimeInterval?
}
#endif

final class StruggleClassifierEngine {
    // Placeholder model IO contract.
    // Replace model later with the same names (or update this map):
    // Inputs: mean_confidence, missing_ratio, motion_energy, torso_stability, joint_coverage
    // Outputs: riskLabel, riskLabelProbability
    static let expectedInputNames = [
        "mean_confidence",
        "missing_ratio",
        "motion_energy",
        "torso_stability",
        "joint_coverage"
    ]
    static let expectedLabelOutputName = "riskLabel"
    static let expectedProbabilityOutputName = "riskLabelProbability"
    static let expectedLabels: Set<String> = Set(StruggleLabel.allCases.map(\.rawValue))
    private static let fallbackLabelOutputNames = [
        expectedLabelOutputName,
        "classLabel",
        "label"
    ]
    private static let fallbackProbabilityOutputNames = [
        expectedProbabilityOutputName,
        "classLabelProbability",
        "classProbability",
        "probabilities"
    ]

#if DEBUG
    private static let forceUnsafeKey = "forceUnsafe"
    private static let forceStruggleKey = "forceStruggle"

    private struct DebugTelemetry {
        var forceUnsafe = false
        var forceStruggle = false
        var inferenceTickCount = 0
        var lastInferenceTimestamp: TimeInterval?
    }

    private static let debugLock = NSLock()
    private static var debugTelemetry = DebugTelemetry()
#endif

    private let model: MLModel?
    private let schemaValid: Bool
    private let modelDescriptionText: String

    var isAvailable: Bool {
        model != nil && schemaValid
    }

    init(bundle: Bundle = .main) {
        print("[ML] StruggleClassifier load started.")
        let loaded = StruggleClassifierEngine.loadModel(from: bundle)
        self.model = loaded.model
        self.schemaValid = loaded.schemaValid
        self.modelDescriptionText = loaded.summary

        print(modelDescriptionText)
        if loaded.model != nil && schemaValid {
            print("[ML] StruggleClassifier load succeeded.")
        } else if loaded.model != nil {
            print("[ML] StruggleClassifier schema mismatch. Falling back to rule-based safety logic.")
        } else {
            print("[ML] StruggleClassifier unavailable. Falling back to rule-based safety logic.")
        }
    }

    func debugDescribeModel() -> String {
        modelDescriptionText
    }

#if DEBUG
    static func debugSnapshot(now: TimeInterval = CACurrentMediaTime()) -> StruggleClassifierDebugSnapshot {
        debugLock.lock()
        let telemetry = debugTelemetry
        debugLock.unlock()

        let age: TimeInterval?
        if let last = telemetry.lastInferenceTimestamp {
            age = max(0, now - last)
        } else {
            age = nil
        }

        return StruggleClassifierDebugSnapshot(
            forceUnsafe: telemetry.forceUnsafe,
            forceStruggle: telemetry.forceStruggle,
            inferenceTickCount: telemetry.inferenceTickCount,
            lastInferenceAgeSeconds: age
        )
    }

    private static func updateDebugTelemetry(forceUnsafe: Bool, forceStruggle: Bool, timestamp: TimeInterval) {
        debugLock.lock()
        debugTelemetry.forceUnsafe = forceUnsafe
        debugTelemetry.forceStruggle = forceStruggle
        debugTelemetry.inferenceTickCount += 1
        debugTelemetry.lastInferenceTimestamp = timestamp
        debugLock.unlock()
    }
#endif

    func predict(window: PoseWindow) -> StrugglePrediction {
#if DEBUG
        // DEBUG forcing is for exercising the pause/logging path, not for proving model
        // quality. The overlay shows these flags so forced states are never mistaken for
        // genuine classifier output during demos.
        let forceU = UserDefaults.standard.bool(forKey: Self.forceUnsafeKey)
        let forceS = UserDefaults.standard.bool(forKey: Self.forceStruggleKey)
        Self.updateDebugTelemetry(forceUnsafe: forceU, forceStruggle: forceS, timestamp: CACurrentMediaTime())

        if forceU {
            return StrugglePrediction(
                label: .unsafe,
                confidence: 0.95,
                riskType: "debug",
                source: .model
            )
        }
        if forceS {
            return StrugglePrediction(
                label: .struggle,
                confidence: 0.90,
                riskType: "debug",
                source: .model
            )
        }
#endif

        // A missing or mismatched Core ML model should never take down the rehab flow.
        // Returning unavailable leaves the rule-based safety layer in charge.
        guard let model, schemaValid else {
            return .unavailable
        }

        let summary = window.summaryFeatures()
        do {
            var input: [String: Any] = [:]
            for key in Self.expectedInputNames {
                input[key] = summary[key] ?? 0
            }
            let provider = try MLDictionaryFeatureProvider(dictionary: input)
            let output = try model.prediction(from: provider)

            let labelFeatureName = Self.resolveLabelFeatureName(
                modelDescription: model.modelDescription,
                output: output
            )
            let predictedRaw = output.featureValue(for: labelFeatureName)?.stringValue ?? StruggleLabel.ok.rawValue
            guard let label = StruggleLabel(rawValue: predictedRaw.uppercased()) else {
                print("[ML] Warning: unexpected class label '\(predictedRaw)'. Falling back this tick.")
                return .unavailable
            }

            var confidence: Float = 0
            let probabilityFeatureName = Self.resolveProbabilityFeatureName(
                modelDescription: model.modelDescription,
                output: output
            )
            if let probFeature = output.featureValue(for: probabilityFeatureName) {
                if let probs = probFeature.dictionaryValue as? [String: Double] {
                    let normalized = Dictionary(uniqueKeysWithValues: probs.map { ($0.key.uppercased(), Float($0.value)) })
                    confidence = normalized[label.rawValue] ?? 0
                } else if let probs = probFeature.dictionaryValue as? [String: NSNumber] {
                    let normalized = Dictionary(uniqueKeysWithValues: probs.map { ($0.key.uppercased(), $0.value.floatValue) })
                    confidence = normalized[label.rawValue] ?? 0
                }
            }

            let riskType = output.featureValue(for: "riskType")?.stringValue
            return StrugglePrediction(
                label: label,
                confidence: confidence,
                riskType: riskType,
                source: .model
            )
        } catch {
            // If model inference fails, return unavailable so rule-based logic remains active.
            print("[ML] Prediction error: \(error). Falling back this tick.")
            return .unavailable
        }
    }

    private static func loadModel(from bundle: Bundle) -> (model: MLModel?, schemaValid: Bool, summary: String) {
        let header = "[ML] StruggleClassifier diagnostics"

        if let direct = bundle.url(forResource: "StruggleClassifier", withExtension: "mlmodelc", subdirectory: "MLModels")
            ?? bundle.url(forResource: "StruggleClassifier", withExtension: "mlmodelc") {
            do {
                let model = try MLModel(contentsOf: direct)
                let inspection = inspect(model: model)
                return (
                    model,
                    inspection.schemaValid,
                    "\(header)\n\(inspection.summary)"
                )
            } catch {
                return (
                    nil,
                    false,
                    "\(header)\nFailed to load compiled model: \(error.localizedDescription)"
                )
            }
        }

        if let sourceURL = bundle.url(forResource: "StruggleClassifier", withExtension: "mlmodel", subdirectory: "MLModels")
            ?? bundle.url(forResource: "StruggleClassifier", withExtension: "mlmodel"),
           let compiledURL = try? MLModel.compileModel(at: sourceURL) {
            do {
                let model = try MLModel(contentsOf: compiledURL)
                let inspection = inspect(model: model)
                return (
                    model,
                    inspection.schemaValid,
                    "\(header)\n\(inspection.summary)"
                )
            } catch {
                return (
                    nil,
                    false,
                    "\(header)\nFailed to load source-compiled model: \(error.localizedDescription)"
                )
            }
        }

        return (
            nil,
            false,
            "\(header)\nModel not found in bundle. Expected StruggleClassifier.mlmodel(c) in MLModels."
        )
    }

    private static func inspect(model: MLModel) -> (schemaValid: Bool, summary: String) {
        let description = model.modelDescription
        let inputKeys = Set(description.inputDescriptionsByName.keys)
        let outputKeys = Set(description.outputDescriptionsByName.keys)

        let expectedInputs = Set(expectedInputNames)
        let missingInputs = expectedInputs.subtracting(inputKeys).sorted()

        let predictedName = description.predictedFeatureName ?? "nil"
        let probabilityName = description.predictedProbabilitiesName ?? "nil"

        let labelCandidates = Set(
            fallbackLabelOutputNames + [description.predictedFeatureName].compactMap { $0 }
        )
        let probabilityCandidates = Set(
            fallbackProbabilityOutputNames + [description.predictedProbabilitiesName].compactMap { $0 }
        )

        let hasLabelOutput = !outputKeys.intersection(labelCandidates).isEmpty
        let hasProbabilityOutput = !outputKeys.intersection(probabilityCandidates).isEmpty

        var parsedLabels: [String] = []
        if let labels = description.classLabels as? [String] {
            parsedLabels = labels.map { $0.uppercased() }
        } else if let labels = description.classLabels as? [NSNumber] {
            parsedLabels = labels.map { "\($0)".uppercased() }
        } else if let labels = description.classLabels {
            parsedLabels = labels.map { String(describing: $0).uppercased() }
        }

        let labelSet = Set(parsedLabels)
        let labelsValid = !labelSet.isEmpty && labelSet == expectedLabels

        let schemaValid = missingInputs.isEmpty && hasLabelOutput && hasProbabilityOutput && labelsValid

        let summaryLines = [
            "inputs: \(Array(inputKeys).sorted())",
            "outputs: \(Array(outputKeys).sorted())",
            "predictedFeatureName: \(predictedName)",
            "predictedProbabilitiesName: \(probabilityName)",
            "labelCandidates: \(Array(labelCandidates).sorted())",
            "probabilityCandidates: \(Array(probabilityCandidates).sorted())",
            "classLabels: \(parsedLabels.sorted())",
            "expectedLabels: \(Array(expectedLabels).sorted())",
            "missingInputs: \(missingInputs)",
            "schemaValid: \(schemaValid)"
        ]

        return (schemaValid, summaryLines.joined(separator: "\n"))
    }

    private static func resolveLabelFeatureName(
        modelDescription: MLModelDescription,
        output: MLFeatureProvider
    ) -> String {
        if let predictedName = modelDescription.predictedFeatureName,
           output.featureValue(for: predictedName) != nil {
            return predictedName
        }

        for candidate in fallbackLabelOutputNames where output.featureValue(for: candidate) != nil {
            return candidate
        }

        return expectedLabelOutputName
    }

    private static func resolveProbabilityFeatureName(
        modelDescription: MLModelDescription,
        output: MLFeatureProvider
    ) -> String {
        if let predictedName = modelDescription.predictedProbabilitiesName,
           output.featureValue(for: predictedName) != nil {
            return predictedName
        }

        for candidate in fallbackProbabilityOutputNames where output.featureValue(for: candidate) != nil {
            return candidate
        }

        return expectedProbabilityOutputName
    }
}
