# Label Mapping Strategy

## Task framing

This model does not diagnose pain from camera data.

The direct classifier target is only:

- `OK`
- `STRUGGLE`
- `UNSAFE`

Pain remains a separate user-confirmed or therapist-reviewed signal outside the direct prediction target.

## Source-specific mapping

## UI-PRMD

UI-PRMD is treated as a bootstrap movement-sequence source first.

Default behavior:

- if no reliable quality metadata exists, keep `primary_label = None`
- those samples remain available for inspection, feature QA, dataset familiarization, and future bootstrap learning workflows
- they are excluded from supervised loss in the current GRU/LSTM training scripts

Conservative direct mapping is allowed only when local metadata is explicit enough:

- clearly correct / clean / high-quality performance -> `OK`
- incomplete / poor quality / incorrect / hesitant performance -> `STRUGGLE`
- severe instability / clearly unsafe / high-risk compensation -> `UNSAFE`

For the current local UI-PRMD copy, the adapter joins each `.skeleton` file with `Participants_with_Performance_Scores.csv`.

Conservative score mapping used now:

- `OK` if `Performance Outcome >= 85` and `Control Factor >= 70`
- `UNSAFE` if `Control Factor <= 30`
- `STRUGGLE` if `Performance Outcome < 85` or `Control Factor < 55`
- otherwise keep `primary_label = None`

This intentionally leaves many public samples unlabeled instead of overstating label certainty.

## PhysioMe local data

PhysioMe exported pose-window JSON provides the direct app labels.

Expected direct labels:

- `OK`
- `STRUGGLE`
- `UNSAFE`

Secondary tags are preserved as supporting metadata, for example:

- `guarding`
- `hesitation`
- `asymmetry`
- `trunk_compensation`
- `low_range`
- `too_fast`
- `too_slow`
- `unstable_hold`

## Training modes supported by the pipeline

## A) labeled only

Use only samples with a direct `primary_label`.

This works with:

- PhysioMe-only training
- conservatively labeled UI-PRMD samples if present locally

## B) bootstrap + fine-tune

Use UI-PRMD as the public bootstrap source and PhysioMe as the app-specific fine-tuning source.

Current practical meaning in this codebase:

- UI-PRMD sequences can be loaded and prepared even when unlabeled
- only labeled UI-PRMD samples contribute to the supervised base-model loss today
- PhysioMe fine-tuning then adapts the model to final app labels and app-specific motion distributions
