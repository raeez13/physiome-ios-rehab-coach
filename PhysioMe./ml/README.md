# PhysioMe ML Pipeline

This folder contains the Python-side data preparation, feature extraction, training, evaluation, fine-tuning, and Core ML export workflow for movement and cohort-sequence classification.

Direct app-side movement-quality labels remain:

- `OK`
- `STRUGGLE`
- `UNSAFE`

This is not a pain-diagnosis pipeline.

## Supported sources

These local sources are supported in this version:

- `UI-PRMD`
- `PhysioMe` local exported pose-window JSON
- `KIMORE` skeleton-only `.skeleton` files

## Local raw dataset placement

Place local data here:

- `ml/datasets/ui_prmd/`
- `ml/datasets/physiome_local/`
- `ml/datasets/kimore/`

You can also point the commands directly at another local folder with `--ui-prmd-root`, `--physiome-root`, or `--kimore-root`.

For your current KIMORE skeleton-only folder, the direct local path is:

- `/Users/raeezjaldin/Downloads/skeleton`

See:

- `ml/docs/dataset_setup.md`
- `ml/docs/label_mapping.md`
- `ml/docs/source_ledger.md`
- `ml/docs/model_options.md`

## Dependency notes

Training and export require local installs of:

- `torch`
- `numpy`
- `pandas`
- `pyyaml`
- `scikit-learn`
- `matplotlib`
- `coremltools`

## KIMORE skeleton-only commands

## 1) Inspect KIMORE

```bash
python3 -m ml.utils.inspect_dataset \
  --dataset kimore \
  --kimore-root "/Users/raeezjaldin/Downloads/skeleton"
```

## 2) Prepare `kimore_only`

```bash
python3 -m ml.utils.prepare_dataset \
  --mode kimore_only \
  --kimore-root "/Users/raeezjaldin/Downloads/skeleton" \
  --exercise-profile kimore_all \
  --output-dir ml/processed \
  --output-name kimore_only
```

## 3) Split `kimore_only`

```bash
python3 -m ml.utils.split_dataset \
  --input-npz ml/processed/kimore_only.npz \
  --manifest-jsonl ml/processed/kimore_only_manifest.jsonl \
  --output-dir ml/processed/kimore_only_splits \
  --exercise-profile kimore_all \
  --strategy stratified_group \
  --seed 42 \
  --train-ratio 0.70 \
  --val-ratio 0.15 \
  --test-ratio 0.15
```

## 4) Train base KIMORE model

```bash
python3 -m ml.training.train \
  --config ml/training/config.yaml \
  --train-npz ml/processed/kimore_only_splits/train.npz \
  --val-npz ml/processed/kimore_only_splits/val.npz \
  --output-dir ml/models/runs/kimore_base
```

## 5) Evaluate base KIMORE model

```bash
python3 -m ml.training.evaluate \
  --checkpoint ml/models/runs/kimore_base/best_model.pt \
  --input ml/processed/kimore_only_splits/test.npz \
  --output-dir ml/models/runs/kimore_base/evaluation
```

## KIMORE baseline with stratified subject-wise splits

- The KIMORE baseline remains a 5-class cohort/group classification task.
- Splits are subject-wise by `subject_id`, so one subject cannot appear in more than one split.
- The preferred split strategy is `stratified_group`, which uses `StratifiedGroupKFold` when available and falls back to a greedy subject allocator if exact label coverage is impossible.
- Split diagnostics are written to:
  - `ml/processed/kimore_only_splits/split_summary.json`
  - `ml/processed/kimore_only_splits/split_label_counts.csv`
  - `ml/processed/kimore_only_splits/split_subject_counts.csv`
- Training now writes `split_trace.json` into the run directory, and evaluation writes `evaluation_input_summary.json` for traceability.

## Notes on KIMORE labels

- The current local task uses skeleton files only.
- RGB and depth are ignored.
- When no local score sidecars are present, the adapter uses the filename cohort token `G###` as the supervised label, producing classes such as `KIMORE_GROUP_001`.
- Raw exercise codes such as `E002..E009` are preserved as `kimore_exercise_002..009` unless a confident mapping is available.
