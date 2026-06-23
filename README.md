# PhysioMe

**An iOS prototype that coaches you through home physiotherapy using the front camera — no markers, wearables or extra sensors.**

PhysioMe uses SwiftUI, AVFoundation and Apple Vision body-pose tracking to watch a movement, count repetitions, give live feedback and step in with a conservative safety pause when something looks off. It is a safety-aware coaching prototype, not a medical diagnostic device: pain is always user-confirmed, and any model output is a support signal rather than a clinical decision.

<!-- Add docs/assets/hero-demo.gif here (exercise selection -> alignment -> live tracking with rep counting). See docs/assets/ASSETS_NEEDED.md -->
<!-- HERO DEMO PLACEHOLDER: replace the line above with the GIF once recorded -->

![Platform: iOS](https://img.shields.io/badge/Platform-iOS-black)
![Swift](https://img.shields.io/badge/Swift-SwiftUI-orange)
![Apple Vision](https://img.shields.io/badge/Apple%20Vision-Pose%20Tracking-blue)
![Core ML](https://img.shields.io/badge/Core%20ML-in%20progress-yellow)
![Python](https://img.shields.io/badge/Python-ML%20pipeline-3776AB)
![Status](https://img.shields.io/badge/Status-Prototype-informational)

---

## Contents

- [Overview](#overview)
- [Why I built it](#why-i-built-it)
- [Key features](#key-features)
- [My contribution](#my-contribution)
- [How it works](#how-it-works)
- [Safety and trust gating](#safety-and-trust-gating)
- [The ML layer](#the-ml-layer)
- [Logging and therapist feedback](#logging-and-therapist-feedback)
- [Technology stack](#technology-stack)
- [Project structure](#project-structure)
- [Setup](#setup)
- [Testing and debugging](#testing-and-debugging)
- [Current limitations](#current-limitations)
- [Future improvements](#future-improvements)
- [Project status](#project-status)

---

## Overview

PhysioMe guides a user through a physiotherapy session at home. You pick an exercise, line yourself up in front of the camera, and the app tracks your body as you move. It counts reps, gives feedback on the movement, and watches for signs that you should stop and rest.

The whole thing runs on the device camera and Apple Vision, so there are no physical markers or external sensors to set up.

Because this is a health-adjacent tool, I kept the framing deliberately careful throughout: warnings and pauses are conservative support actions, not diagnoses. The app never claims to detect injury or pain on its own.

## Why I built it

Home rehab exercises are easy to do incorrectly when no one is watching, and people often push through movements that hurt. I wanted to see how far an on-device camera could go towards giving useful, real-time guidance — counting reps, flagging poor tracking conditions, and offering a safe way to pause and report pain — without pretending to replace a clinician.

## Key features

| | Feature |
|---|---|
| **Guided sessions** | Pick an exercise and launch a guided session, starting with an alignment/preparation stage before tracking begins. |
| **Live pose tracking** | Live camera preview via AVFoundation with Apple Vision body-pose tracking and a skeleton overlay. |
| **Rep counting & feedback** | Rule-based rep counting and movement feedback, with exercise-specific analysis for shoulder raise, Deep Squat, Active Straight Leg Raise and other configured exercises. |
| **Tracking-quality warnings** | Guidance for low light, out-of-frame, occlusion and initialisation, kept separate from movement warnings. |
| **Open-palm pause** | Apple Vision hand-pose tracking lets you pause hands-free with an open-palm gesture. |
| **Safety pause & pain reporting** | A conservative safety pause overlay, plus a pause menu to report pain, reduce difficulty, take a break or resume, and a detailed pain report sheet. |
| **Session logging** | Structured JSONL session review logs and local therapist pain-event logs. |

<!-- Add the feature screenshots below as a table once captured. See docs/assets/ASSETS_NEEDED.md -->
<!--
| Home / selection | Alignment | Live tracking |
|---|---|---|
| ![Home](docs/assets/home-exercise-selection.png) | ![Alignment](docs/assets/alignment-stage.png) | ![Live tracking](docs/assets/live-tracking.png) |
| Tracking warning | Safety pause | Pain report |
| ![Warning](docs/assets/tracking-warning.png) | ![Pause](docs/assets/safety-pause.png) | ![Pain report](docs/assets/pain-report.png) |
-->

## My contribution

This is my own prototype, and I wrote the iOS app and the supporting ML pipeline. That covers the SwiftUI interface and overlays, the pose-processing and exercise logic, the trust gating and safety-pause flow, the open-palm gesture pause, the pain-reporting flow, the session logging, and the offline Python training and Core ML export workflow.

The app is a prototype rather than a finished product, and several parts (most notably the ML runtime contract) are still being aligned — I've been explicit about that in the limitations below rather than overstating what works today.

## How it works

A session moves through alignment, an active tracking phase, and a stop/completion step that writes a structured log.

```mermaid
flowchart TD
    A[Select exercise] --> B[Configure PoseViewModel]
    B --> C[Alignment phase: check relevant joints visible]
    C -->|progress reached| D[Countdown]
    D --> E[startSession]
    E --> F[CameraView streams sample buffers]
    F --> G[Apple Vision body + hand pose per frame]
    G --> H[Filter points by confidence -> app coordinates]
    H --> I{Trust gates: body visible & logic trustworthy?}
    I -->|yes| J[analyzeMovement -> active exercise logic]
    J --> K[Rep counting, phase, hints published to UI]
    K --> L{Safety checks, warnings, ML, gesture pause}
    L -->|trigger| M[Safety pause / pause menu / pain prompt]
    L -->|ok| K
    K --> N[Stop / complete]
    N --> O[Write SessionReviewRecord JSONL]
    O --> P[Optional: send auto-pause therapist event]
```

### Pose tracking and exercise logic

`CameraView` owns the AVFoundation capture session and feeds `CMSampleBuffer` frames into `PoseViewModel`, which runs `VNDetectHumanBodyPoseRequest` for body joints and `VNDetectHumanHandPoseRequest` for the open-palm pause. Deep Squat can attempt a 3D body-pose path when available but keeps a fallback route, because live portrait lower-body tracking can be unreliable.

The exercise logic works from joint coordinates and confidence values, required-joint lists per exercise, angles (shoulder, knee, hip, ankle), and movement phases (start, raising/descending, holding, lowering/ascending). Consecutive-frame gates reduce flicker, and thresholds live in config structs such as `ExerciseEngineConfig` and `DeepSquatConfig`.

Simple angle-based exercises use `RepAnalyzer`. More complex ones such as Deep Squat and Active Straight Leg Raise have dedicated analysis functions, because their phases and safety warnings need exercise-specific metrics.

## Safety and trust gating

Safety is conservative by design — the app does not treat every Vision output as reliable.

```mermaid
flowchart LR
    V[Vision output] --> T{Trust gates}
    T -->|confidence / missing joints / body presence| OK[Trusted]
    T -->|fails| G[Tracking guidance: low light / out of frame / occlusion]
    OK --> R[Movement-risk scoring: severity, decay, cooldown]
    R -->|risk pattern| PP[Pain prompt]
    R -->|sustained unsafe/struggle| H[ML hysteresis]
    H --> SP[Safety pause: rest + resume]
    G -->|sustained loss| SP
```

The design separates tracking warnings from movement warnings, adds grace periods to avoid noisy startup warnings, and uses out-of-frame timers that ignore short drops, warn after sustained loss and pause after longer loss. Pain prompts are triggered by movement-risk patterns rather than tracking loss alone, and the ML hysteresis requires sustained unsafe/struggle predictions before acting.

A warning or pause is a conservative support action, not a clinical diagnosis.

## The ML layer

The ML infrastructure is **partially integrated**, and the app's reliable behaviour today comes from the rule-based safety, trust gates and fallback logic — not the model.

On the app side, `StruggleClassifierEngine` is a Core ML wrapper that tries to load a bundled `StruggleClassifier` model, validates its schema, and predicts one of `OK`, `STRUGGLE` or `UNSAFE`. `PoseWindowBuffer` buffers pose frames and can produce both normalised temporal keypoints and compact summary features. The current Swift wrapper expects summary features: `mean_confidence`, `missing_ratio`, `motion_energy`, `torso_stability` and `joint_coverage`.

The Python pipeline is further along. It prepares temporal feature tensors, trains GRU/LSTM classifiers, and exports Core ML packages. The exported contract currently expects a `pose_sequence` tensor, documented in `ml/exports/model_io_contract.md`.

So the training/export path exists, the Swift wrapper exists, but the feature contract between the exported GRU model and the Swift runtime still needs aligning. It is fairest to describe ML here as a support pathway under development.

<details>
<summary>Offline evaluation (confusion matrices)</summary>

The Python pipeline trains on local datasets including KIMORE and UI-PRMD. Evaluation confusion matrices generated during training runs live under `PhysioMe./ml/models/runs/`, for example:

- `ml/models/runs/kimore_base_stratified/evaluation/evaluation_confusion_matrix.png`
- `ml/models/runs/ui_prmd_base/evaluation/evaluation_confusion_matrix.png`

These are training artefacts from public datasets, not validation on PhysioMe-collected data.
</details>

## Logging and therapist feedback

`SessionEventServices.swift` defines the logging types: `SessionInteractionEvent`, `TherapistPainEvent`, `SessionReviewRecord`, `TherapistEventService` and `SessionReviewStore`.

A session review record captures the session ID, exercise name, start/end time, completion status, warning counts, pause timestamps, tracking-loss timestamps, pain events, interaction events, and completed vs target reps. These are written as JSONL files, which are simple to append, inspect and import into later tools.

`TherapistEventSender.swift` builds a network payload for auto-pause events. The endpoint is currently a placeholder, so this path demonstrates the intended integration rather than a production backend.

## Technology stack

- **iOS app:** Swift, SwiftUI, AVFoundation
- **Pose & gesture tracking:** Apple Vision (body + hand pose), Core ML (in progress)
- **Maths/logic:** rule-based rep counting, angle maths, trust gating, hysteresis
- **ML pipeline:** Python, PyTorch (GRU/LSTM), Core ML export
- **Datasets (offline training):** UI-PRMD, KIMORE, and PhysioMe local exported pose-window JSON
- **Logging:** structured JSONL

## Project structure

> Note: the app source currently lives in a folder named `PhysioMe.` (with a trailing dot).

| Folder | Purpose |
|---|---|
| `App/` | Main iOS app source and bundled resources |
| `App/Sources/Views/` | SwiftUI screens, overlays, camera view, pause/pain/debug UI |
| `App/Sources/ViewModels/` | Pose tracking, exercise state, rep counting, safety state, ML wrapper, temporal window buffer |
| `App/Sources/Services/` | Logging, event sending, pose recording, angle maths, service helpers |
| `App/Sources/Debug/` | DEBUG-only pose and safety self-tests |
| `App/MLModels/` | Bundled Core ML model placeholder / compiled model location |
| `ml/adapters/` | Dataset adapters for local public/app-specific pose datasets |
| `ml/utils/` | Schema, feature extraction, inspection, preparation and split utilities |
| `ml/models/` | PyTorch model definitions such as GRU/LSTM classifiers |
| `ml/training/` | Training, evaluation and fine-tuning scripts |
| `ml/exports/` | Core ML export script and model I/O contract documentation |
| `ml/processed/` | Generated processed datasets and split files |

<details>
<summary>Key files and responsibilities</summary>

| File | Purpose | Notes / limitations |
|---|---|---|
| `ViewModels/PoseViewModel.swift` | Main app state and pose-processing brain: Vision handling, exercise analysis, rep counting, trust gates, safety/gesture pause, pain prompts, ML scheduling, logging | Very large file; a production version should split responsibilities |
| `Views/CameraView.swift` | AVFoundation camera bridge: permission, capture session, sample buffers, preview layer, hardware zoom | Orientation/mirroring must stay consistent with Vision and overlays |
| `Views/ExerciseSessionView.swift` | Main guided exercise screen: alignment, countdown, active UI, coach demo, feedback cards, pause/pain overlays, completion | Large UI file with several responsibilities |
| `Services/SessionEventServices.swift` | Local structured event logging: events, pain reports, review records, JSONL stores | Local prototype logs, not secure clinical storage |
| `ViewModels/PoseWindowBuffer.swift` | Temporal pose buffer: downsamples and normalises pose windows, builds summary features | Summary path does not yet match the full Python GRU export contract |
| `ViewModels/StruggleClassifierEngine.swift` | Core ML wrapper: loads model, validates schema, handles DEBUG forced labels, predicts OK/STRUGGLE/UNSAFE | Runtime expects summary features; exported GRU expects `pose_sequence` |
| `ViewModels/StrugglePrediction.swift` | Shared ML/safety types: labels, prediction source, pause state, pain levels, trigger context | `heuristicFallback` exists as a source but is not a complete classifier path |
| `ViewModels/StruggleHysteresisPolicy.swift` | Stable safety decision policy requiring sustained predictions before pause/clear | Timing thresholds are heuristic and need validation |
| `Views/PauseSafetyOverlayView.swift` | Safety pause UI: reason, rest countdown, resume readiness, try again, end, pain report | Depends on upstream logic for actual safety clearance |
| `Views/PauseActionSheetView.swift` | Manual/gesture pause menu: report pain, reduce difficulty, break, resume | UI only; state/logging handled elsewhere |
| `Views/PainReportSheetView.swift` | Detailed pain report: body area, score, feeling type, onset, notes, next action | User-reported only; not diagnostic |
| `Views/MLDebugOverlayView.swift` | DEBUG inference overlay: label, confidence, source, force flags, inference age, risk/tracking lines | DEBUG-only; not production UX |
| `Views/DebugSettingsView.swift` | DEBUG controls: force flags, risk injection, gate tuning, self-tests, pose recording | Test tooling, not model validation |
| `Debug/PoseSafetySelfTests.swift` | DEBUG sanity tests: buffer, hysteresis, gesture, rep stability, Deep Squat, ASLR | Not a formal XCTest suite |
| `Services/TherapistEventSender.swift` | Auto-pause event network sender: encodes and posts payload | Endpoint is placeholder, lacks auth/retry |
| `Services/PoseRecordingService.swift` | DEBUG pose-window export to JSON for training/debugging | Manual labels, prototype file naming |
| `Services/AngleMath.swift` | Angle helper: 2D joint angle from three points | 2D only |
| `ml/training/train.py` | Training entry wrapper, delegates to `train_runtime.py` | Thin wrapper |
| `ml/training/train_runtime.py` | PyTorch training loop: data, GRU/LSTM, train, evaluate, save best checkpoint + metrics | Quality depends on labelled data coverage |
| `ml/exports/export_coreml.py` | Core ML export: PyTorch checkpoint -> `.mlpackage` + I/O contract | Contract must align with Swift runtime before full deployment |
| `ml/exports/model_io_contract.md` | Exported model contract: `pose_sequence` shape, feature ordering, labels, preprocessing | Highlights current mismatch with the Swift summary-feature wrapper |
| `ml/models/gru_classifier.py` | GRU sequence classifier over pose feature sequences | Performance depends on data/validation |
| `ml/utils/feature_extraction.py` | Python feature creation: alignment, coordinates, confidence, velocities, angles, symmetry, exercise metrics | Swift runtime does not yet reproduce this full path |

</details>

## Setup

<details>
<summary>iOS app</summary>

1. Open `PhysioMe..xcodeproj` in Xcode.
2. Build and run on a device or simulator with camera access (a real device is recommended for live pose tracking).
3. Grant camera permission when prompted.
4. Select an exercise, complete the alignment phase, and start a session.

DEBUG builds expose extra tooling (the ML debug overlay, debug settings and self-tests) that is not present in normal use.
</details>

<details>
<summary>Python ML pipeline</summary>

The `ml/` folder holds the data preparation, feature extraction, training, evaluation, fine-tuning and Core ML export workflow.

Supported local sources in this version: UI-PRMD, KIMORE skeleton-only `.skeleton` files, and PhysioMe local exported pose-window JSON. Place local datasets under `ml/datasets/` (or point the commands at another folder with `--ui-prmd-root`, `--physiome-root` or `--kimore-root`).

See the docs in `ml/docs/` (`dataset_setup.md`, `label_mapping.md`, `model_options.md`, `source_ledger.md`) and `ml/exports/model_io_contract.md` for details.
</details>

## Testing and debugging

The codebase includes several debug tools rather than a formal test suite:

- `MLDebugOverlayView` shows the current label, confidence, source, force flags, inference age, and risk/gate/tracking/exercise/hysteresis lines.
- `DebugSettingsView` allows forced unsafe/struggle predictions, movement-risk injection, gate and pain-cooldown tuning, self-test execution and pose-window recording.
- `PoseSafetySelfTests` contains DEBUG sanity checks for pose-window buffering, hysteresis, rep stability, open-palm pause, Deep Squat and ASLR.
- `PoseRecordingService` saves labelled pose windows to JSON for later training.
- DEBUG builds print tracking diagnostics: frame rate, observation counts, gate state, missing joints and rejection reasons.

Manual testing should cover: starting each exercise from alignment; confirming the live preview and skeleton overlay; checking rep counts do not jump after pause/resume; testing open-palm pause; testing out-of-frame and low-light guidance; forcing unsafe/struggle in DEBUG to verify the safety pause and event logging; and recording pose windows for OK/STRUGGLE/UNSAFE.

## Current limitations

- Camera angle and room setup affect body visibility.
- Low light can reduce Vision joint confidence.
- Users can move partly out of frame.
- Apple Vision may miss lower-body joints, especially with occlusion or awkward camera orientation.
- 3D body-pose support for Deep Squat is guarded because it can be unreliable in the live portrait path.
- Thresholds are heuristic and need clinical/user validation.
- Pain is user-reported, not diagnosed.
- The Core ML runtime and Python GRU export currently have a model I/O contract mismatch.
- Training data coverage is limited.
- The therapist event network sender uses a placeholder endpoint.
- Local JSONL logs are not a secure production medical record system.

## Future improvements

- Align Swift runtime preprocessing with the exported temporal Core ML model contract.
- Collect more labelled PhysioMe pose windows for OK, STRUGGLE and UNSAFE.
- Add subject-wise validation and confusion-matrix reporting for app-collected data.
- Add a secure therapist backend and dashboard.
- Add authentication, encryption and a retention policy for clinical logs.
- Move debug self-tests into formal XCTest targets.
- Split `PoseViewModel` into smaller services (pose processing, exercise engines, safety, ML, gesture pause, logging).
- Add per-user calibration for camera distance, mobility level and exercise thresholds.
- Improve accessibility settings for voice, text size, contrast and manual controls.
- Add more exercises using the existing config-driven architecture.
- Add better backend syncing and offline retry logic for therapist events.
- Validate safety thresholds with clinicians and representative users.

## Project status

Prototype, under active development. The rule-based tracking, safety and logging paths work; the Core ML runtime contract and a secure therapist backend are still in progress. It is intended as a research/coaching prototype, not a medical device.
