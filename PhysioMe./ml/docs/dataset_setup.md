# Dataset Setup

## Supported sources in this pipeline

These local sources are supported:

- `UI-PRMD`
- `PhysioMe` local exported pose-window JSON
- `KIMORE` skeleton-only `.skeleton` sequences

This pipeline does not download datasets for you and does not modify the Swift iOS app.

## Local folder placement

Place the datasets here:

- `ml/datasets/ui_prmd/`
- `ml/datasets/physiome_local/`
- `ml/datasets/kimore/`

You can also point commands directly at another local root with `--ui-prmd-root`, `--physiome-root`, or `--kimore-root`.

## UI-PRMD expectations

Accepted roots:

- the top-level download folder
- the inner `Stroke Rehabilitation Exercise Data/` folder
- the direct `KINECT_Skeleton_Data/` folder

Expected files:

- `KINECT_Skeleton_Data/*.skeleton`
- `Participants_with_Performance_Scores.csv`
- optional `Participants_Information.csv`

Important scope note:

- `Exercise Type 1` is mapped to `arm_raise`
- `Exercise Type 5` is mapped to `deep_squat`
- `Exercise Type 2/3/4` are ingested as unsupported public exercise types and are filtered out by the current v1 presets

## PhysioMe expectations

Place exported PhysioMe pose-window JSON files under:

- `ml/datasets/physiome_local/`

The adapter expects the same export shape currently produced by the app-side recording path, including fields such as:

- `exerciseName`
- `label`
- `jointOrder`
- `normalizedKeypoints`
- `timestampStart`
- `timestampEnd`
- `fps`
- optional `secondaryTags`
- optional `trackingQualityScore`
- optional `rawKeypoints`

## KIMORE skeleton-only expectations

Place local KIMORE skeleton files under:

- `ml/datasets/kimore/`

Or point commands straight at the local folder you currently have:

- `/Users/raeezjaldin/Downloads/skeleton`

Current supported raw file pattern:

- `G001S001E002R001.skeleton`

The adapter currently assumes:

- `G###` is the cohort/group token
- `S###` is the subject token
- `E###` is the exercise token
- `R###` is the repetition or trial token
- the file body follows a Kinect-style frame/body/joint layout with 25 joints

Current label policy for skeleton-only local KIMORE:

- if no sidecar metadata is present, the pipeline uses the filename cohort token as the supervised label, for example `KIMORE_GROUP_001`
- this supports base-model benchmarking on KIMORE cohorts but is not the same as the app pipeline’s `OK` / `STRUGGLE` / `UNSAFE` labels

Exercise normalization for the current local skeleton folder:

- unresolved exercise codes such as `E002..E009` are preserved as `kimore_exercise_002..009`
- if you later add local sidecar metadata with clearer exercise names, the adapter will preserve those metadata fields and still avoid inventing mappings when uncertain

## Inspect dataset contents

Inspect only KIMORE:


```bash
python3 -m ml.utils.inspect_dataset \
  --dataset kimore \
  --kimore-root "/Users/raeezjaldin/Downloads/skeleton"
```

## Prepare processed outputs

Prepare a train-ready KIMORE-only dataset:

```bash
python3 -m ml.utils.prepare_dataset \
  --mode kimore_only \
  --kimore-root "/Users/raeezjaldin/Downloads/skeleton" \
  --exercise-profile kimore_all \
  --output-dir ml/processed \
  --output-name kimore_only
```

Create subject-wise train/val/test splits:

```bash
python3 -m ml.utils.split_dataset \
  --input-npz ml/processed/kimore_only.npz \
  --manifest-jsonl ml/processed/kimore_only_manifest.jsonl \
  --output-dir ml/processed/kimore_only_splits \
  --exercise-profile kimore_all
```
