//
//  StruggleHysteresisPolicy.swift
//  PhysioMe.
//

import Foundation

enum StruggleHysteresisEvent: Equatable {
    case triggerPause(label: StruggleLabel, sustainedDuration: TimeInterval)
    case clearPause
}

struct StruggleHysteresisDebugState: Equatable {
    let unsafeSustainElapsed: TimeInterval
    let struggleSustainElapsed: TimeInterval
    let clearOkElapsed: TimeInterval
    let isPaused: Bool
}

struct StruggleHysteresisPolicy {
    var unsafeMinConfidence: Float = 0.80
    var struggleMinConfidence: Float = 0.80
    var okClearMinConfidence: Float = 0.70

    var unsafeSustainSeconds: TimeInterval = 1.5
    var struggleSustainSeconds: TimeInterval = 3.0
    var clearSustainSeconds: TimeInterval = 2.0

    private(set) var isPaused = false

    private var unsafeStart: TimeInterval?
    private var struggleStart: TimeInterval?
    private var okClearStart: TimeInterval?

    mutating func reset() {
        isPaused = false
        unsafeStart = nil
        struggleStart = nil
        okClearStart = nil
    }

    mutating func markResumed() {
        isPaused = false
        unsafeStart = nil
        struggleStart = nil
        okClearStart = nil
    }

    mutating func consume(prediction: StrugglePrediction, timestamp: TimeInterval) -> StruggleHysteresisEvent? {
        // Hysteresis keeps safety decisions stable: one noisy prediction cannot
        // pause the user, and one optimistic OK tick cannot immediately clear a
        // safety pause.
        if isPaused {
            if prediction.label == .ok, prediction.confidence >= okClearMinConfidence {
                if okClearStart == nil {
                    okClearStart = timestamp
                }
                let elapsed = timestamp - (okClearStart ?? timestamp)
                if elapsed >= clearSustainSeconds {
                    isPaused = false
                    unsafeStart = nil
                    struggleStart = nil
                    okClearStart = nil
                    return .clearPause
                }
            } else {
                okClearStart = nil
            }
            return nil
        }

        okClearStart = nil

        if prediction.label == .unsafe, prediction.confidence >= unsafeMinConfidence {
            if unsafeStart == nil {
                unsafeStart = timestamp
            }
            let elapsed = timestamp - (unsafeStart ?? timestamp)
            if elapsed >= unsafeSustainSeconds {
                isPaused = true
                struggleStart = nil
                okClearStart = nil
                return .triggerPause(label: .unsafe, sustainedDuration: elapsed)
            }
        } else {
            unsafeStart = nil
        }

        if prediction.label == .struggle, prediction.confidence >= struggleMinConfidence {
            if struggleStart == nil {
                struggleStart = timestamp
            }
            let elapsed = timestamp - (struggleStart ?? timestamp)
            if elapsed >= struggleSustainSeconds {
                isPaused = true
                unsafeStart = nil
                okClearStart = nil
                return .triggerPause(label: .struggle, sustainedDuration: elapsed)
            }
        } else {
            struggleStart = nil
        }

        return nil
    }

    func debugState(at timestamp: TimeInterval) -> StruggleHysteresisDebugState {
        let unsafeElapsed = max(0, timestamp - (unsafeStart ?? timestamp))
        let struggleElapsed = max(0, timestamp - (struggleStart ?? timestamp))
        let clearElapsed = max(0, timestamp - (okClearStart ?? timestamp))

        return StruggleHysteresisDebugState(
            unsafeSustainElapsed: unsafeStart == nil ? 0 : unsafeElapsed,
            struggleSustainElapsed: struggleStart == nil ? 0 : struggleElapsed,
            clearOkElapsed: okClearStart == nil ? 0 : clearElapsed,
            isPaused: isPaused
        )
    }
}
