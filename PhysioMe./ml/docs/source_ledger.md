# Source Ledger

## UI-PRMD

- Local path: `ml/datasets/ui_prmd/`
- What it contributes: public bootstrap Kinect skeleton sequences plus conservative public quality-score labels when available
- Limitations: the current local copy exposes `Exercise Type 1..5`; only types `1` and `5` overlap cleanly with the current PhysioMe v1 exercise families (`arm_raise` and `deep_squat`)

## PhysioMe local data

- Local path: `ml/datasets/physiome_local/`
- What it contributes: app-specific labeled pose windows with direct `OK` / `STRUGGLE` / `UNSAFE` targets, secondary tags, and tracking-quality metadata
- Limitations: dataset quality depends on local export consistency, label balance, and tracking quality from the app capture path

## KIMORE skeleton-only data

- Local path: `ml/datasets/kimore/`
- What it contributes: Kinect-style `.skeleton` motion sequences parsed into the shared sequence schema for inspection, feature extraction, preparation, splitting, training, and evaluation
- Current supported scope: skeleton files only; RGB and depth are ignored in this pipeline path
- Current label policy when only raw skeleton files are present: the filename cohort token `G###` is used as the supervised class target (for example `KIMORE_GROUP_001`) so a base model can be trained and evaluated without inventing `OK` / `STRUGGLE` / `UNSAFE` labels
- Limitations: raw KIMORE exercise codes such as `E002..E009` are preserved as `kimore_exercise_002..009` unless a confident mapping is available; score or clinical metadata is only attached when local sidecar CSV/JSON files are actually present
