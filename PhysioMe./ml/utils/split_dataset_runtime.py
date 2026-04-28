"""Create subject-wise train/val/test splits for prepared pose sequence bundles."""

from __future__ import annotations

import argparse
from collections import Counter, defaultdict
import logging
from pathlib import Path
import random
from typing import Any

import numpy as np

from .dataset_runtime_common import EXERCISE_PRESETS, selected_exercises
from .io_helpers import configure_logging, load_npz, read_jsonl, write_csv, write_json, write_jsonl
from .metrics_core import decode_label, resolve_label_order

try:  # pragma: no cover - optional dependency guard
    from sklearn.model_selection import StratifiedGroupKFold
except Exception:  # pragma: no cover - defensive import
    StratifiedGroupKFold = None


LOGGER = logging.getLogger("ml.split")


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input-npz", type=Path, required=True)
    parser.add_argument("--manifest-jsonl", type=Path, required=True)
    parser.add_argument("--output-dir", type=Path, required=True)
    parser.add_argument("--exercise-profile", choices=sorted(EXERCISE_PRESETS), default=None)
    parser.add_argument("--exercise", action="append", default=[])
    parser.add_argument("--strategy", choices=["stratified_group", "subject_shuffle"], default="stratified_group")
    parser.add_argument("--train-ratio", type=float, default=0.70)
    parser.add_argument("--val-ratio", type=float, default=0.15)
    parser.add_argument("--test-ratio", type=float, default=0.15)
    parser.add_argument("--balance-physiome", choices=["none", "oversample", "undersample"], default="none")
    parser.add_argument("--seed", type=int, default=42)
    parser.add_argument("--verbose", action="store_true")
    return parser


def main() -> None:
    parser = build_parser()
    args = parser.parse_args()
    configure_logging(args.verbose)

    bundle = load_npz(args.input_npz)
    manifest = read_jsonl(args.manifest_jsonl)
    if not manifest:
        raise SystemExit("No prepared samples found. Run prepare_dataset.py first.")

    chosen_exercises = selected_exercises(args.exercise_profile, args.exercise)
    filtered_indices = [
        index for index, row in enumerate(manifest)
        if not chosen_exercises or row.get("exercise_family") in chosen_exercises
    ]
    if not filtered_indices:
        raise SystemExit("Requested exercise filter produced zero samples.")

    manifest = [manifest[index] for index in filtered_indices]
    subset = _slice_bundle(bundle, filtered_indices)
    labels = np.asarray(subset["labels"], dtype=np.int64)
    label_order = _label_order_from_bundle(subset, manifest)

    split_result = _build_split_indices(
        manifest=manifest,
        labels=labels,
        label_order=label_order,
        strategy=args.strategy,
        train_ratio=args.train_ratio,
        val_ratio=args.val_ratio,
        test_ratio=args.test_ratio,
        seed=args.seed,
    )
    split_indices = split_result["indices"]
    warnings = list(split_result["warnings"])

    train_indices = split_indices["train"]
    if args.balance_physiome != "none":
        train_indices = _rebalance_physiome_train_indices(manifest, train_indices, args.balance_physiome, args.seed)
        split_indices["train"] = train_indices
        warnings.append(f"Applied {args.balance_physiome} PhysioMe rebalancing to the training split only.")

    split_rows = {
        split_name: [manifest[index] for index in indices]
        for split_name, indices in split_indices.items()
    }
    split_subject_sets = {
        split_name: {str(row.get("subject_id") or "") for row in rows}
        for split_name, rows in split_rows.items()
    }

    for split_name, rows in split_rows.items():
        if not rows:
            raise SystemExit(f"Split {split_name!r} is empty. Adjust ratios or split strategy and retry.")

    overlap_warnings = validate_group_disjointness(split_subject_sets)
    warnings.extend(overlap_warnings)
    if overlap_warnings:
        raise SystemExit("Subject overlap detected between splits. Aborting before writing invalid bundles.")

    diagnostics = summarize_split_distribution(
        split_rows=split_rows,
        label_order=label_order,
        requested_strategy=args.strategy,
        applied_strategy=str(split_result["applied_strategy"]),
        ratios={"train": args.train_ratio, "val": args.val_ratio, "test": args.test_ratio},
        seed=args.seed,
        candidate_scores=split_result.get("candidate_scores", {}),
        warnings=warnings,
    )

    args.output_dir.mkdir(parents=True, exist_ok=True)
    for split_name, indices in split_indices.items():
        split_bundle = _slice_bundle(subset, indices)
        split_manifest = split_rows[split_name]
        split_npz = args.output_dir / f"{split_name}.npz"
        split_jsonl = args.output_dir / f"{split_name}_manifest.jsonl"
        split_csv = args.output_dir / f"{split_name}_metadata.csv"
        np.savez_compressed(split_npz, **split_bundle)
        write_jsonl(split_jsonl, split_manifest)
        write_csv(split_csv, split_manifest)

    write_json(args.output_dir / "split_summary.json", diagnostics)
    write_csv(args.output_dir / "split_label_counts.csv", _split_label_count_rows(diagnostics))
    write_csv(args.output_dir / "split_subject_counts.csv", _split_subject_count_rows(split_rows))

    for warning in warnings:
        LOGGER.warning("%s", warning)
    print(f"split manifests and NPZ bundles written to {args.output_dir}")


def _label_order_from_bundle(bundle: dict[str, Any], manifest: list[dict[str, Any]]) -> list[str]:
    if "label_order" in bundle:
        return resolve_label_order(preferred=np.asarray(bundle["label_order"]).astype(str).tolist())
    labels = [row.get("primary_label") for row in manifest]
    return resolve_label_order(labels=labels)


def _slice_bundle(bundle: dict[str, Any], indices: list[int]) -> dict[str, Any]:
    sliced: dict[str, Any] = {}
    passthrough_keys = {"feature_names", "summary_feature_names", "label_order"}
    for key, value in bundle.items():
        if key in passthrough_keys:
            sliced[key] = value
            continue
        sliced[key] = value[indices]
    return sliced


def _build_split_indices(
    *,
    manifest: list[dict[str, Any]],
    labels: np.ndarray,
    label_order: list[str],
    strategy: str,
    train_ratio: float,
    val_ratio: float,
    test_ratio: float,
    seed: int,
) -> dict[str, Any]:
    total = train_ratio + val_ratio + test_ratio
    if abs(total - 1.0) > 1e-6:
        raise SystemExit("train/val/test ratios must sum to 1.0")

    candidate_scores: dict[str, float] = {}
    warnings: list[str] = []

    if strategy == "subject_shuffle":
        indices = _subject_shuffle_split(manifest, train_ratio, val_ratio, test_ratio, seed)
        candidate_scores["subject_shuffle"] = _split_objective(indices, manifest, labels, label_order, train_ratio, val_ratio, test_ratio)
        warnings.extend(_missing_label_warnings(indices, manifest, labels, label_order))
        return {
            "indices": indices,
            "warnings": warnings,
            "applied_strategy": "subject_shuffle",
            "candidate_scores": candidate_scores,
        }

    stratified_result = _stratified_group_split(manifest, labels, label_order, train_ratio, val_ratio, test_ratio, seed)
    if stratified_result is not None:
        candidate_scores["stratified_group"] = stratified_result["score"]
        warnings.extend(stratified_result["warnings"])
        if stratified_result["missing_label_count"] == 0:
            return {
                "indices": stratified_result["indices"],
                "warnings": warnings,
                "applied_strategy": "stratified_group",
                "candidate_scores": candidate_scores,
            }
        warnings.append(
            "StratifiedGroupKFold produced at least one split with missing labels; attempting greedy fallback for better coverage."
        )

    fallback_result = _greedy_subject_fallback(manifest, labels, label_order, train_ratio, val_ratio, test_ratio, seed)
    candidate_scores["greedy_fallback"] = fallback_result["score"]
    warnings.extend(fallback_result["warnings"])

    if stratified_result is None:
        applied = "greedy_fallback"
        chosen = fallback_result
    else:
        stratified_tuple = (stratified_result["missing_label_count"], stratified_result["score"])
        fallback_tuple = (fallback_result["missing_label_count"], fallback_result["score"])
        if fallback_tuple < stratified_tuple:
            applied = "greedy_fallback"
            chosen = fallback_result
        else:
            applied = "stratified_group"
            chosen = stratified_result

    warnings.extend(_missing_label_warnings(chosen["indices"], manifest, labels, label_order))
    return {
        "indices": chosen["indices"],
        "warnings": _dedupe_preserving_order(warnings),
        "applied_strategy": applied,
        "candidate_scores": candidate_scores,
    }


def _subject_shuffle_split(
    manifest: list[dict[str, Any]],
    train_ratio: float,
    val_ratio: float,
    test_ratio: float,
    seed: int,
) -> dict[str, list[int]]:
    subject_to_indices: dict[str, list[int]] = defaultdict(list)
    for index, row in enumerate(manifest):
        subject_to_indices[str(row.get("subject_id", f"subject_{index}"))].append(index)

    subjects = list(subject_to_indices.keys())
    random.Random(seed).shuffle(subjects)
    train_cut = max(1, int(len(subjects) * train_ratio)) if subjects else 0
    val_cut = train_cut + int(len(subjects) * val_ratio)

    train_subjects = set(subjects[:train_cut])
    val_subjects = set(subjects[train_cut:val_cut])
    test_subjects = set(subjects[val_cut:])
    if not test_subjects and val_subjects:
        moved_subject = next(iter(val_subjects))
        val_subjects.remove(moved_subject)
        test_subjects.add(moved_subject)

    split_indices = {"train": [], "val": [], "test": []}
    for subject, indices in subject_to_indices.items():
        if subject in train_subjects:
            split_indices["train"].extend(indices)
        elif subject in val_subjects:
            split_indices["val"].extend(indices)
        else:
            split_indices["test"].extend(indices)
    return {name: sorted(indices) for name, indices in split_indices.items()}


def _stratified_group_split(
    manifest: list[dict[str, Any]],
    labels: np.ndarray,
    label_order: list[str],
    train_ratio: float,
    val_ratio: float,
    test_ratio: float,
    seed: int,
) -> dict[str, Any] | None:
    if StratifiedGroupKFold is None:
        return None

    warnings: list[str] = []
    all_indices = np.arange(len(manifest), dtype=np.int64)
    first_stage = _sgkf_stage_indices(
        manifest=manifest,
        labels=labels,
        candidate_indices=all_indices,
        holdout_ratio=val_ratio + test_ratio,
        seed=seed,
        stage_name="train_vs_temp",
    )
    if first_stage is None:
        warnings.append("StratifiedGroupKFold could not create the train/temp split with the available subject-label counts.")
        return None

    train_indices = np.sort(first_stage["keep"]).tolist()
    temp_indices = np.sort(first_stage["holdout"]).tolist()
    if not temp_indices or not train_indices:
        warnings.append("StratifiedGroupKFold produced an empty train or temp split.")
        return None

    second_stage = _sgkf_stage_indices(
        manifest=manifest,
        labels=labels,
        candidate_indices=np.asarray(temp_indices, dtype=np.int64),
        holdout_ratio=test_ratio / (val_ratio + test_ratio),
        seed=seed,
        stage_name="val_vs_test",
    )
    if second_stage is None:
        warnings.append("StratifiedGroupKFold could not stratify the temp split into validation and test.")
        return None

    val_indices = np.sort(second_stage["keep"]).tolist()
    test_indices = np.sort(second_stage["holdout"]).tolist()
    indices = {"train": train_indices, "val": val_indices, "test": test_indices}
    warnings.extend(_missing_label_warnings(indices, manifest, labels, label_order))
    return {
        "indices": indices,
        "warnings": _dedupe_preserving_order(warnings),
        "score": _split_objective(indices, manifest, labels, label_order, train_ratio, val_ratio, test_ratio),
        "missing_label_count": _missing_label_count(indices, labels, label_order),
    }


def _sgkf_stage_indices(
    *,
    manifest: list[dict[str, Any]],
    labels: np.ndarray,
    candidate_indices: np.ndarray,
    holdout_ratio: float,
    seed: int,
    stage_name: str,
) -> dict[str, np.ndarray] | None:
    if StratifiedGroupKFold is None or candidate_indices.size == 0:
        return None

    stage_subjects = np.asarray(
        [str(manifest[index].get("subject_id") or f"subject_{index}") for index in candidate_indices],
        dtype=object,
    )
    stage_labels = np.asarray(labels[candidate_indices], dtype=np.int64)
    subject_to_label = _subject_label_lookup(stage_subjects, stage_labels)
    if not subject_to_label:
        return None
    max_splits = min(len(subject_to_label), min(Counter(subject_to_label.values()).values()))
    if max_splits < 2:
        return None

    candidate_k_values = range(2, max_splits + 1)
    best: tuple[float, float, dict[str, np.ndarray]] | None = None
    dummy = np.zeros((candidate_indices.size, 1), dtype=np.float32)
    overall_label_counts = Counter(int(value) for value in stage_labels.tolist())
    overall_subject_count = len(subject_to_label)

    for n_splits in candidate_k_values:
        splitter = StratifiedGroupKFold(n_splits=n_splits, shuffle=True, random_state=seed)
        for keep_rel, holdout_rel in splitter.split(dummy, stage_labels, groups=stage_subjects):
            keep_indices = candidate_indices[np.asarray(keep_rel, dtype=np.int64)]
            holdout_indices = candidate_indices[np.asarray(holdout_rel, dtype=np.int64)]
            holdout_label_counts = Counter(int(labels[index]) for index in holdout_indices.tolist())
            holdout_subject_ratio = len({str(manifest[index].get("subject_id")) for index in holdout_indices.tolist()}) / max(overall_subject_count, 1)
            holdout_sample_ratio = holdout_indices.size / max(candidate_indices.size, 1)
            label_score = 0.0
            for label_value, total_count in overall_label_counts.items():
                actual = holdout_label_counts.get(label_value, 0) / max(holdout_indices.size, 1)
                expected = total_count / max(candidate_indices.size, 1)
                label_score += abs(actual - expected)
            ratio_score = abs(holdout_sample_ratio - holdout_ratio) + abs(holdout_subject_ratio - holdout_ratio)
            score = (label_score * 2.5) + ratio_score
            candidate = (
                float(score),
                abs((1.0 / n_splits) - holdout_ratio),
                {
                    "keep": np.sort(keep_indices),
                    "holdout": np.sort(holdout_indices),
                    "stage": stage_name,
                    "n_splits": n_splits,
                },
            )
            if best is None or candidate < best:
                best = candidate

    return None if best is None else best[2]


def _greedy_subject_fallback(
    manifest: list[dict[str, Any]],
    labels: np.ndarray,
    label_order: list[str],
    train_ratio: float,
    val_ratio: float,
    test_ratio: float,
    seed: int,
) -> dict[str, Any]:
    warnings: list[str] = [
        "Using greedy subject-level fallback splitting because exact stratified group splitting was unavailable or incomplete."
    ]
    split_names = ["train", "val", "test"]
    ratios = {"train": train_ratio, "val": val_ratio, "test": test_ratio}
    subject_payloads = _build_subject_payloads(manifest, labels, label_order)
    rng = random.Random(seed)

    split_subjects: dict[str, list[dict[str, Any]]] = {name: [] for name in split_names}
    split_label_counts: dict[str, Counter[int]] = {name: Counter() for name in split_names}
    split_sample_counts: dict[str, int] = {name: 0 for name in split_names}

    label_to_subjects: dict[int, list[dict[str, Any]]] = defaultdict(list)
    for payload in subject_payloads:
        label_to_subjects[payload["dominant_label"]].append(payload)
    for payloads in label_to_subjects.values():
        payloads.sort(key=lambda item: (-item["sample_count"], item["subject_id"]))

    remaining_subjects: dict[str, dict[str, Any]] = {payload["subject_id"]: payload for payload in subject_payloads}
    desired_label_samples = {
        split: {label_index: int(round(count * ratios[split])) for label_index, count in Counter(labels.tolist()).items()}
        for split in split_names
    }
    desired_samples = {split: len(manifest) * ratios[split] for split in split_names}
    desired_subjects = {split: len(subject_payloads) * ratios[split] for split in split_names}

    for label_value, payloads in sorted(label_to_subjects.items(), key=lambda item: (len(item[1]), item[0])):
        available = [payload for payload in payloads if payload["subject_id"] in remaining_subjects]
        if not available:
            continue
        if len(available) < len(split_names):
            warnings.append(
                f"Label {decode_label(label_value, label_order) or label_value} has only {len(available)} subjects; full three-way coverage is impossible."
            )
        ranked_splits = sorted(split_names, key=lambda name: (-desired_samples[name], name))
        for split_name, payload in zip(ranked_splits, available[: min(len(available), len(split_names))]):
            _assign_subject_payload(
                payload=payload,
                split_name=split_name,
                split_subjects=split_subjects,
                split_label_counts=split_label_counts,
                split_sample_counts=split_sample_counts,
            )
            remaining_subjects.pop(payload["subject_id"], None)

    remaining = list(remaining_subjects.values())
    remaining.sort(
        key=lambda payload: (
            payload["label_subject_count"],
            -payload["sample_count"],
            rng.random(),
        )
    )
    for payload in remaining:
        best_split = min(
            split_names,
            key=lambda split_name: _assignment_score(
                payload=payload,
                split_name=split_name,
                split_label_counts=split_label_counts,
                split_sample_counts=split_sample_counts,
                split_subjects=split_subjects,
                desired_label_samples=desired_label_samples,
                desired_samples=desired_samples,
                desired_subjects=desired_subjects,
            ),
        )
        _assign_subject_payload(
            payload=payload,
            split_name=best_split,
            split_subjects=split_subjects,
            split_label_counts=split_label_counts,
            split_sample_counts=split_sample_counts,
        )

    _ensure_non_empty_splits(split_subjects, split_label_counts, split_sample_counts)
    indices = {
        split_name: sorted(index for payload in payloads for index in payload["indices"])
        for split_name, payloads in split_subjects.items()
    }
    warnings.extend(_missing_label_warnings(indices, manifest, labels, label_order))
    return {
        "indices": indices,
        "warnings": _dedupe_preserving_order(warnings),
        "score": _split_objective(indices, manifest, labels, label_order, train_ratio, val_ratio, test_ratio),
        "missing_label_count": _missing_label_count(indices, labels, label_order),
    }


def _build_subject_payloads(
    manifest: list[dict[str, Any]],
    labels: np.ndarray,
    label_order: list[str],
) -> list[dict[str, Any]]:
    subject_to_indices: dict[str, list[int]] = defaultdict(list)
    subject_to_labels: dict[str, list[int]] = defaultdict(list)
    for index, row in enumerate(manifest):
        subject = str(row.get("subject_id", f"subject_{index}"))
        subject_to_indices[subject].append(index)
        subject_to_labels[subject].append(int(labels[index]))

    label_subject_counts: Counter[int] = Counter()
    dominant_labels: dict[str, int] = {}
    for subject, values in subject_to_labels.items():
        dominant = Counter(values).most_common(1)[0][0]
        dominant_labels[subject] = dominant
        label_subject_counts[dominant] += 1

    payloads: list[dict[str, Any]] = []
    for subject, indices in subject_to_indices.items():
        label_counts = Counter(int(labels[index]) for index in indices)
        dominant = dominant_labels[subject]
        payloads.append(
            {
                "subject_id": subject,
                "indices": sorted(indices),
                "sample_count": len(indices),
                "label_counts": label_counts,
                "dominant_label": dominant,
                "dominant_label_name": decode_label(dominant, label_order) or str(dominant),
                "label_subject_count": int(label_subject_counts[dominant]),
            }
        )
    return payloads


def _subject_label_lookup(subjects: np.ndarray, labels: np.ndarray) -> dict[str, int]:
    lookup: dict[str, int] = {}
    for subject, label in zip(subjects.tolist(), labels.tolist()):
        lookup.setdefault(str(subject), int(label))
    return lookup


def _assignment_score(
    *,
    payload: dict[str, Any],
    split_name: str,
    split_label_counts: dict[str, Counter[int]],
    split_sample_counts: dict[str, int],
    split_subjects: dict[str, list[dict[str, Any]]],
    desired_label_samples: dict[str, dict[int, int]],
    desired_samples: dict[str, float],
    desired_subjects: dict[str, float],
) -> float:
    after_samples = split_sample_counts[split_name] + payload["sample_count"]
    sample_score = abs(after_samples - desired_samples[split_name]) / max(sum(desired_samples.values()), 1.0)
    subject_score = abs((len(split_subjects[split_name]) + 1) - desired_subjects[split_name]) / max(sum(desired_subjects.values()), 1.0)

    label_score = 0.0
    for label_value, count in payload["label_counts"].items():
        current = split_label_counts[split_name][label_value]
        expected = desired_label_samples[split_name].get(label_value, 0)
        label_score += abs((current + count) - expected) / max(expected or count or 1, 1)

    empty_penalty = 0.0 if split_subjects[split_name] else -0.15
    return (label_score * 2.5) + (sample_score * 2.0) + subject_score + empty_penalty


def _assign_subject_payload(
    *,
    payload: dict[str, Any],
    split_name: str,
    split_subjects: dict[str, list[dict[str, Any]]],
    split_label_counts: dict[str, Counter[int]],
    split_sample_counts: dict[str, int],
) -> None:
    split_subjects[split_name].append(payload)
    split_label_counts[split_name].update(payload["label_counts"])
    split_sample_counts[split_name] += payload["sample_count"]


def _ensure_non_empty_splits(
    split_subjects: dict[str, list[dict[str, Any]]],
    split_label_counts: dict[str, Counter[int]],
    split_sample_counts: dict[str, int],
) -> None:
    empty_splits = [name for name, payloads in split_subjects.items() if not payloads]
    while empty_splits:
        donor = max(split_subjects, key=lambda name: len(split_subjects[name]))
        if len(split_subjects[donor]) <= 1:
            break
        moved = split_subjects[donor].pop()
        split_label_counts[donor].subtract(moved["label_counts"])
        split_sample_counts[donor] -= moved["sample_count"]
        recipient = empty_splits.pop(0)
        _assign_subject_payload(
            payload=moved,
            split_name=recipient,
            split_subjects=split_subjects,
            split_label_counts=split_label_counts,
            split_sample_counts=split_sample_counts,
        )
        empty_splits = [name for name, payloads in split_subjects.items() if not payloads]


def summarize_split_distribution(
    *,
    split_rows: dict[str, list[dict[str, Any]]],
    label_order: list[str],
    requested_strategy: str,
    applied_strategy: str,
    ratios: dict[str, float],
    seed: int,
    candidate_scores: dict[str, float],
    warnings: list[str],
) -> dict[str, Any]:
    all_rows = [row for rows in split_rows.values() for row in rows]
    total_samples = len(all_rows)
    total_subjects = len({str(row.get("subject_id") or "") for row in all_rows})

    summary = {
        "requested_strategy": requested_strategy,
        "applied_strategy": applied_strategy,
        "seed": seed,
        "ratios": ratios,
        "label_order": list(label_order),
        "total_sample_count": total_samples,
        "total_subject_count": total_subjects,
        "split_sizes": {},
        "subject_counts_per_split": {},
        "label_counts_per_split": {},
        "label_percentages_per_split": {},
        "missing_labels_per_split": {},
        "candidate_scores": candidate_scores,
        "warnings": _dedupe_preserving_order(warnings),
        "splits": {},
    }

    for split_name, rows in split_rows.items():
        label_counts = Counter(row.get("primary_label") or "UNLABELED" for row in rows)
        source_counts = Counter(str(row.get("source_dataset")) for row in rows)
        exercise_counts = Counter(str(row.get("exercise_family")) for row in rows)
        subject_ids = [str(row.get("subject_id") or "") for row in rows]
        subjects = sorted({subject_id for subject_id in subject_ids if subject_id})
        missing = [label for label in label_order if label_counts.get(label, 0) == 0]
        present = [label for label in label_order if label_counts.get(label, 0) > 0]
        label_percentages = {
            label: float(label_counts.get(label, 0) / len(rows)) if rows else 0.0
            for label in label_order
        }
        summary["split_sizes"][split_name] = len(rows)
        summary["subject_counts_per_split"][split_name] = len(subjects)
        summary["label_counts_per_split"][split_name] = {label: int(label_counts.get(label, 0)) for label in label_order}
        summary["label_percentages_per_split"][split_name] = label_percentages
        summary["missing_labels_per_split"][split_name] = missing
        summary["splits"][split_name] = {
            "sample_count": len(rows),
            "sample_fraction": float(len(rows) / total_samples) if total_samples else 0.0,
            "subject_count": len(subjects),
            "subject_fraction": float(len(subjects) / total_subjects) if total_subjects else 0.0,
            "subject_ids": subjects,
            "label_counts": {label: int(label_counts.get(label, 0)) for label in label_order},
            "label_percentages": label_percentages,
            "present_labels": present,
            "missing_labels": missing,
            "by_exercise": dict(sorted(exercise_counts.items())),
            "by_source": dict(sorted(source_counts.items())),
        }
        if missing:
            summary["warnings"].append(
                f"Split {split_name!r} is missing labels: {', '.join(missing)}"
            )

    summary["warnings"] = _dedupe_preserving_order(summary["warnings"])
    return summary


def validate_group_disjointness(split_subject_sets: dict[str, set[str]]) -> list[str]:
    warnings: list[str] = []
    split_names = sorted(split_subject_sets)
    for index, left in enumerate(split_names):
        for right in split_names[index + 1:]:
            overlap = sorted(subject for subject in (split_subject_sets[left] & split_subject_sets[right]) if subject)
            if overlap:
                warnings.append(
                    f"Subject overlap detected between {left} and {right}: {', '.join(overlap[:10])}"
                )
    return warnings


def _missing_label_warnings(
    split_indices: dict[str, list[int]],
    manifest: list[dict[str, Any]],
    labels: np.ndarray,
    label_order: list[str],
) -> list[str]:
    warnings: list[str] = []
    for split_name, indices in split_indices.items():
        label_counts = Counter(int(labels[index]) for index in indices)
        missing = [
            label
            for label_index, label in enumerate(label_order)
            if label_counts.get(label_index, 0) == 0
        ]
        if missing:
            warnings.append(f"Split {split_name!r} is missing labels: {', '.join(missing)}")
        if not indices:
            warnings.append(f"Split {split_name!r} is empty.")
    return warnings


def _missing_label_count(split_indices: dict[str, list[int]], labels: np.ndarray, label_order: list[str]) -> int:
    count = 0
    for indices in split_indices.values():
        label_counts = Counter(int(labels[index]) for index in indices)
        for label_index in range(len(label_order)):
            if label_counts.get(label_index, 0) == 0:
                count += 1
    return count


def _split_objective(
    split_indices: dict[str, list[int]],
    manifest: list[dict[str, Any]],
    labels: np.ndarray,
    label_order: list[str],
    train_ratio: float,
    val_ratio: float,
    test_ratio: float,
) -> float:
    ratios = {"train": train_ratio, "val": val_ratio, "test": test_ratio}
    total_samples = max(len(manifest), 1)
    total_subjects = max(len({str(row.get("subject_id") or "") for row in manifest}), 1)
    overall_label_counts = Counter(int(value) for value in labels.tolist())
    objective = 0.0
    for split_name, indices in split_indices.items():
        sample_ratio = len(indices) / total_samples
        subject_ratio = len({str(manifest[index].get("subject_id") or "") for index in indices}) / total_subjects
        objective += abs(sample_ratio - ratios[split_name]) + abs(subject_ratio - ratios[split_name])
        split_label_counts = Counter(int(labels[index]) for index in indices)
        for label_index in range(len(label_order)):
            expected = overall_label_counts.get(label_index, 0) / total_samples
            actual = split_label_counts.get(label_index, 0) / max(len(indices), 1)
            objective += abs(actual - expected)
    return float(objective)


def _split_label_count_rows(summary: dict[str, Any]) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    for split_name, counts in summary["label_counts_per_split"].items():
        percentages = summary["label_percentages_per_split"].get(split_name, {})
        for label, count in counts.items():
            rows.append(
                {
                    "split": split_name,
                    "label": label,
                    "count": int(count),
                    "percentage": float(percentages.get(label, 0.0)),
                }
            )
    return rows


def _split_subject_count_rows(split_rows: dict[str, list[dict[str, Any]]]) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    for split_name, payload in split_rows.items():
        subject_samples: dict[str, int] = Counter(str(row.get("subject_id") or "") for row in payload)
        subject_labels: dict[str, str] = {}
        for row in payload:
            subject = str(row.get("subject_id") or "")
            subject_labels.setdefault(subject, str(row.get("primary_label") or "UNLABELED"))
        for subject_id in sorted(subject_samples):
            rows.append(
                {
                    "split": split_name,
                    "subject_id": subject_id,
                    "label": subject_labels.get(subject_id, "UNLABELED"),
                    "sample_count": int(subject_samples[subject_id]),
                }
            )
    return rows


def _rebalance_physiome_train_indices(
    manifest: list[dict[str, Any]],
    train_indices: list[int],
    mode: str,
    seed: int,
) -> list[int]:
    physiome_by_label: dict[str, list[int]] = defaultdict(list)
    passthrough_indices: list[int] = []
    for index in train_indices:
        row = manifest[index]
        label = row.get("primary_label")
        if row.get("source_dataset") == "PhysioMe" and label in {"OK", "STRUGGLE", "UNSAFE"}:
            physiome_by_label[str(label)].append(index)
        else:
            passthrough_indices.append(index)

    if not physiome_by_label:
        return train_indices

    rng = random.Random(seed)
    label_counts = {label: len(indices) for label, indices in physiome_by_label.items()}
    target = max(label_counts.values()) if mode == "oversample" else min(label_counts.values())
    balanced_indices: list[int] = list(passthrough_indices)
    for label, indices in physiome_by_label.items():
        if len(indices) == target:
            balanced_indices.extend(indices)
            continue
        if mode == "oversample":
            balanced_indices.extend(indices)
            balanced_indices.extend(rng.choices(indices, k=target - len(indices)))
        else:
            balanced_indices.extend(rng.sample(indices, k=target))
    rng.shuffle(balanced_indices)
    return balanced_indices


def _dedupe_preserving_order(values: list[str]) -> list[str]:
    seen: set[str] = set()
    deduped: list[str] = []
    for value in values:
        if not value or value in seen:
            continue
        seen.add(value)
        deduped.append(value)
    return deduped
