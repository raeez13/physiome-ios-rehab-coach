# PhysioMe Project Code Overview

## 1. Project Summary

PhysioMe is an iOS telerehabilitation prototype for guided home physiotherapy. The app uses the device camera, AVFoundation, SwiftUI, and Apple Vision body-pose tracking to coach users through exercise sessions without physical markers or external sensors.

The system supports exercise preparation, live pose tracking, repetition counting, movement feedback, conservative safety pauses, open-palm pause control, pain confirmation prompts, structured session logging, and a partially integrated ML pathway for broad movement-quality classification.

The app should be described as a safety-aware rehabilitation coaching prototype, not as a medical diagnostic device. Pain is user-confirmed, and model outputs are support signals rather than final clinical decisions.

## 2. Main Features

- Exercise selection and guided session launch.
- Alignment/preparation stage before active tracking starts.
- Live camera preview using AVFoundation.
- Apple Vision body-pose tracking.
- Apple Vision hand-pose tracking for open-palm pause.
- Rule-based rep counting and exercise feedback.
- Exercise-specific movement analysis for shoulder raise, Deep Squat, Active Straight Leg Raise, and related configured exercises.
- Trust gating using joint confidence, missing joints, body presence, and tracking quality.
- Tracking guidance for low light, out-of-frame, occlusion, and initialization.
- Conservative safety pause overlay.
- Open-palm gesture pause flow.
- Pain/discomfort prompt and detailed pain report sheet.
- Session pause actions such as report pain, reduce difficulty, take break, or resume.
- Structured JSONL session review logs.
- Local therapist pain-event JSONL logging.
- Auto-pause therapist event payload sender with placeholder endpoint.
- Pose-window recording for DEBUG training data capture.
- DEBUG ML overlay, force unsafe/struggle flags, risk injection, and pose safety self-tests.
- Offline Python ML pipeline for temporal OK / STRUGGLE / UNSAFE classifier training and Core ML export.
- Partial Core ML runtime wrapper in Swift.

## 3. Codebase Structure

| Folder | Purpose |
| --- | --- |
| `App/` | Main iOS app source code and bundled app resources. |
| `App/Sources /Views/` | SwiftUI screens, overlays, camera view, pause/pain/debug UI. |
| `App/Sources /ViewModels/` | Pose tracking, exercise state, rep counting, safety state, ML wrapper, temporal window buffer. |
| `App/Sources /Services/` | Logging, event sending, pose recording, angle math, and service helpers. |
| `App/Sources /Debug/` | DEBUG-only pose and safety self-tests. |
| `App/MLModels/` | Bundled Core ML model placeholder / compiled model location. |
| `ml/adapters/` | Dataset adapters for local public/app-specific pose datasets. |
| `ml/utils/` | Schema, feature extraction, inspection, preparation, and split utilities. |
| `ml/models/` | PyTorch model definitions such as GRU/LSTM classifiers. |
| `ml/training/` | Training, evaluation, and fine-tuning scripts. |
| `ml/exports/` | Core ML export script and model I/O contract documentation. |
| `ml/processed/` | Generated processed datasets and split files. |

## 4. Important Files and Responsibilities

| File path | Purpose | Main responsibilities | Notes / limitations |
| --- | --- | --- | --- |
| `App/Sources /ViewModels/PoseViewModel.swift` | Main app state and pose-processing brain. | Vision request handling, exercise analysis, rep counting, trust gates, safety pause, gesture pause, pain prompts, ML inference scheduling, logging. | Very large file; production version should split responsibilities. |
| `App/Sources /Views/CameraView.swift` | AVFoundation camera bridge. | Camera permission, capture session setup, sample buffer delivery, preview layer, hardware zoom. | Orientation/mirroring must stay consistent with Vision and overlays. |
| `App/Sources /Views/ExerciseSessionView.swift` | Main guided exercise screen. | Alignment flow, countdown, active session UI, coach demo, camera preview, feedback cards, pause/pain overlays, completion view. | Large UI file with several responsibilities. |
| `App/Sources /Services/SessionEventServices.swift` | Local structured event logging. | Defines session events, pain reports, session review records, JSONL append stores. | Local prototype logs, not secure production clinical storage. |
| `App/Sources /ViewModels/PoseWindowBuffer.swift` | Temporal pose buffer. | Downsamples recent pose frames, normalizes pose windows, creates summary ML features. | Summary feature path does not yet match full Python GRU export contract. |
| `App/Sources /ViewModels/StruggleClassifierEngine.swift` | Core ML wrapper. | Loads model, validates schema, handles DEBUG forced labels, predicts OK / STRUGGLE / UNSAFE. | Runtime expects summary features; exported GRU model expects `pose_sequence`. |
| `App/Sources /ViewModels/StrugglePrediction.swift` | Shared ML/safety types. | Defines prediction labels, prediction source, safety pause state, pain report levels, pause trigger context. | `heuristicFallback` exists as a source but is not a complete classifier path. |
| `App/Sources /ViewModels/StruggleHysteresisPolicy.swift` | Stable safety decision policy. | Requires sustained unsafe/struggle/OK predictions before pause or clear. | Timing thresholds are heuristic and need validation. |
| `App/Sources /Views/PauseSafetyOverlayView.swift` | Safety pause UI. | Displays reason, rest countdown, resume readiness, try again, end exercise, pain report. | Depends on upstream logic for actual safety clearance. |
| `App/Sources /Views/PauseActionSheetView.swift` | Manual/gesture pause menu. | Lets user report pain, reduce difficulty, take break, or resume. | UI-only; state/logging handled elsewhere. |
| `App/Sources /Views/PainReportSheetView.swift` | Detailed pain report UI. | Captures body area, score, feeling type, onset, notes, and next action. | User-reported only; not diagnostic. |
| `App/Sources /Views/MLDebugOverlayView.swift` | DEBUG inference overlay. | Shows ML label, confidence, source, force flags, inference age, risk/tracking debug lines. | DEBUG-only; not production UX. |
| `App/Sources /Views/DebugSettingsView.swift` | DEBUG controls. | Force unsafe/struggle, inject risk warnings, tune debug gates, run self-tests, record pose windows. | Test tooling, not model validation. |
| `App/Sources /Debug/PoseSafetySelfTests.swift` | DEBUG sanity tests. | Exercises buffer, hysteresis, gesture, rep stability, Deep Squat, ASLR checks. | Not a formal XCTest suite. |
| `App/Sources /Services/TherapistEventSender.swift` | Auto-pause event network sender. | Encodes and posts therapist auto-pause payload. | Endpoint is placeholder and lacks auth/retry. |
| `App/Sources /Services/PoseRecordingService.swift` | DEBUG pose-window export. | Writes labelled pose windows to JSON for later training/debugging. | Manual labels and prototype file naming. |
| `App/Sources /Services/AngleMath.swift` | Angle helper. | Calculates 2D joint angle from three points. | 2D only. |
| `ml/training/train.py` | Training entry wrapper. | Delegates to `train_runtime.py`. | Thin wrapper, not the main training implementation. |
| `ml/training/train_runtime.py` | PyTorch training loop. | Loads data, builds GRU/LSTM, trains, evaluates, saves best checkpoint and metrics. | Model quality depends on labelled data coverage. |
| `ml/exports/export_coreml.py` | Core ML export. | Converts trained PyTorch checkpoint to `.mlpackage` and writes I/O contract. | Export contract must be aligned with Swift runtime before full deployment. |
| `ml/exports/model_io_contract.md` | Exported model contract. | Documents `pose_sequence` shape, feature ordering, labels, preprocessing. | Highlights current mismatch with Swift summary-feature wrapper. |
| `ml/models/gru_classifier.py` | GRU sequence classifier. | Defines temporal classifier over pose feature sequences. | Architecture exists, but performance depends on data/validation. |
| `ml/utils/feature_extraction.py` | Python feature creation. | Canonical joint alignment, coordinates, confidence, velocities, angles, symmetry, exercise-specific metrics. | Swift runtime does not yet reproduce this full path. |

## 5. Main App Flow

1. The user opens the app and selects an exercise from the app flow.
2. `ExerciseSessionView` configures `PoseViewModel` with the selected `Exercise`.
3. The alignment phase starts and checks whether enough relevant joints are visible.
4. Once alignment reaches the required progress, a countdown begins.
5. `startExercise()` calls `PoseViewModel.startSession()`.
6. `CameraView` streams camera sample buffers into `PoseViewModel.handleSampleBuffer(...)`.
7. Apple Vision body pose and hand pose requests run on each frame.
8. Pose points are filtered by confidence and converted into app coordinates.
9. Trust gates decide whether the body is sufficiently visible and whether movement logic can be trusted.
10. `analyzeMovement(...)` routes to the active exercise logic.
11. Rep counting, progress, movement phase, and hints are published to the UI.
12. Safety checks, movement warnings, optional ML inference, and gesture pause checks run during the session.
13. If needed, a safety pause, manual pause menu, or pain prompt appears.
14. Session events are collected during the exercise.
15. On stop/completion, the app writes a structured `SessionReviewRecord` to JSONL.
16. Auto-pause therapist events can be prepared and sent through the placeholder network sender.

## 6. Pose Tracking and Exercise Logic

The app uses Apple Vision to detect human body pose points from camera frames. `CameraView` owns the AVFoundation capture session and sends `CMSampleBuffer` frames into `PoseViewModel`.

`PoseViewModel` runs `VNDetectHumanBodyPoseRequest` for body joints and `VNDetectHumanHandPoseRequest` for the open-palm pause gesture. Deep Squat can attempt a 3D body-pose path when available, but the code keeps a fallback route because live portrait lower-body tracking can be unreliable.

Exercise logic uses:

- Joint coordinates.
- Joint confidence values.
- Required joint lists per exercise.
- Angles such as shoulder, knee, hip, or ankle-related movement metrics.
- Movement phases such as start, raising/descending, holding, lowering/ascending.
- Consecutive-frame gates to reduce flicker.
- Thresholds stored in exercise config structs such as `ExerciseEngineConfig` and `DeepSquatConfig`.

Simple angle-based exercises use `RepAnalyzer`. More complex exercises such as Deep Squat and Active Straight Leg Raise have specialized analysis functions because their phases and safety warnings need exercise-specific metrics.

## 7. Safety and Trust Gating

Safety is conservative by design. The app avoids treating every Vision output as reliable.

The safety design includes:

- Required joint confidence checks.
- Missing-joint ratio tracking.
- Body presence checks.
- Exercise-specific presence requirements.
- Tracking warnings separated from movement warnings.
- Low-light / out-of-frame / occlusion guidance.
- Grace periods to avoid noisy startup warnings.
- Out-of-frame timers that ignore short drops, warn after sustained loss, and pause after longer loss.
- Movement-risk scoring with severity, decay, and cooldown.
- Pain prompts triggered by movement-risk patterns, not by tracking loss alone.
- Safety pause states with rest and resume logic.
- ML hysteresis requiring sustained unsafe/struggle predictions.

The app avoids overclaiming unsafe movement detection. A warning or pause is a conservative support action, not a clinical diagnosis.

## 8. ML / AI Layer

The iOS app contains a Core ML wrapper in `StruggleClassifierEngine`. It attempts to load a bundled `StruggleClassifier` model, validates the model schema, and predicts one of:

- `OK`
- `STRUGGLE`
- `UNSAFE`

The runtime app buffers pose frames with `PoseWindowBuffer`. It can create both normalized temporal keypoints and compact summary features. The current Swift classifier wrapper expects summary features:

- `mean_confidence`
- `missing_ratio`
- `motion_energy`
- `torso_stability`
- `joint_coverage`

The Python ML pipeline is more advanced. It prepares temporal feature tensors, trains GRU/LSTM classifiers, and exports Core ML packages. The exported model contract currently expects a `pose_sequence` tensor, as documented in `ml/exports/model_io_contract.md`.

This means the ML infrastructure is partially integrated:

- The Python training/export path exists.
- The Swift Core ML wrapper exists.
- The final feature contract between exported GRU model and Swift runtime still needs alignment.

It is safest to describe ML as a support pathway under development. The app's currently reliable behaviour comes from rule-based safety, trust gates, and fallback logic.

## 9. Logging and Therapist Feedback

The app creates structured logs for review.

`SessionEventServices.swift` defines:

- `SessionInteractionEvent`
- `TherapistPainEvent`
- `SessionReviewRecord`
- `TherapistEventService`
- `SessionReviewStore`

Session review records include:

- Session ID.
- Exercise name.
- Start/end time.
- Completion status.
- Warning counts.
- Pause timestamps.
- Tracking loss timestamps.
- Pain events.
- Interaction events.
- Completed reps and target reps.

These records are written as JSONL files, which are simple to append, inspect, and import into later tools.

`TherapistEventSender.swift` builds a network payload for auto-pause events. The current endpoint is a placeholder, so the network path demonstrates the intended integration rather than a production backend.

## 10. Error Handling and Limitations

Known limitations visible in the code:

- Camera angle and room setup affect body visibility.
- Low light can reduce Vision joint confidence.
- Users can move partly out of frame.
- Apple Vision may miss lower-body joints, especially with occlusion or awkward camera orientation.
- 3D body-pose support for Deep Squat is guarded because it can be unreliable in the live portrait path.
- Thresholds are heuristic and need clinical/user validation.
- Pain is user-reported, not diagnosed.
- Core ML runtime and Python GRU export currently have a model I/O contract mismatch.
- Training data coverage is limited.
- Therapist event network sender uses a placeholder endpoint.
- Local JSONL logs are not a secure production medical record system.

## 11. Testing and Debugging

The codebase includes several debug tools:

- `MLDebugOverlayView` shows current label, confidence, source, force flags, inference age, risk line, gate line, tracking line, exercise line, and hysteresis status.
- `DebugSettingsView` allows forced unsafe/struggle predictions, movement-risk injection, gate tuning, pain cooldown tuning, self-test execution, and pose-window recording.
- `PoseSafetySelfTests` contains DEBUG sanity checks for pose window buffering, hysteresis, rep stability, open-palm pause, Deep Squat, and ASLR logic.
- `PoseRecordingService` saves labelled pose windows to JSON for later training.
- Tracking diagnostics print useful information about frame rate, observation counts, gate state, missing joints, and rejection reasons in DEBUG builds.

Manual testing should include:

- Starting each exercise from alignment.
- Confirming the live camera preview and skeleton overlay.
- Verifying rep counts do not jump after pause/resume.
- Testing open-palm pause.
- Testing out-of-frame guidance.
- Testing low-light guidance.
- Forcing unsafe/struggle in DEBUG to verify safety pause and event logging.
- Recording pose windows for OK/STRUGGLE/UNSAFE.

## 12. Future Improvements

- Align Swift runtime preprocessing with the exported temporal Core ML model contract.
- Collect more labelled PhysioMe pose windows for OK, STRUGGLE, and UNSAFE.
- Add stronger subject-wise validation and confusion-matrix reporting for app-collected data.
- Add a secure therapist backend and dashboard.
- Add authentication, encryption, and retention policy for clinical logs.
- Move debug self-tests into formal XCTest targets.
- Split `PoseViewModel` into smaller services for pose processing, exercise engines, safety, ML, gesture pause, and logging.
- Add per-user calibration for camera distance, mobility level, and exercise thresholds.
- Improve accessibility settings for voice, text size, contrast, and manual controls.
- Add more exercises using the existing config-driven architecture.
- Add better backend syncing and offline retry logic for therapist events.
- Validate safety thresholds with clinicians and representative users.
