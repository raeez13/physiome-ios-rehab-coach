"""Prepare raw sequence sources into train-ready tensors and manifests."""

from __future__ import annotations

import argparse
from collections import Counter
from pathlib import Path
from typing import Any

import numpy as np

from ..adapters import load_kimore_sequences, load_physiome_sequences, load_ui_prmd_sequences
from .dataset_runtime_common import EXERCISE_PRESETS, PREPARE_MODE_CHOICES, selected_exercises
from .feature_config import get_feature_profile
from .feature_extraction import FeatureExtractionError, extract_feature_bundle
from .io_helpers import configure_logging, save_npz, write_csv, write_json, write_jsonl
from .metrics_core import encode_label, resolve_label_order
from .schema import SequenceSample


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mode", choices=PREPARE_MODE_CHOICES, default="combined")
    parser.add_argument("--ui-prmd-root", type=Path, default=Path("ml/datasets/ui_prmd"))
    parser.add_argument("--physiome-root", type=Path, default=Path("ml/datasets/physiome_local"))
    parser.add_argument("--kimore-root", type=Path, default=Path("ml/datasets/kimore"))
    parser.add_argument("--exercise-profile", choices=sorted(EXERCISE_PRESETS), default=None)
    parser.add_argument("--exercise", action="append", default=[])
    parser.add_argument("--output-dir", type=Path, default=Path("ml/processed"))
    parser.add_argument("--output-name", type=str, default="prepared_sequences")
    parser.add_argument("--min-tracking-quality", type=float, default=0.35)
    parser.add_argument("--max-missing-ratio", type=float, default=0.55)
    parser.add_argument("--min-frames", type=int, default=15)
    parser.add_argument("--verbose", action="store_true")
    return parser


def main() -> None:
    parser = build_parser()
    args = parser.parse_args()
    configure_logging(args.verbose)

    chosen_exercises = selected_exercises(args.exercise_profile, args.exercise)
    samples: list[SequenceSample] = []
    dataset_stats: dict[str, Any] = {}

    if args.mode in {"combined", "ui_prmd_only", "combined_with_kimore"}:
        ui_samples, ui_stats = load_ui_prmd_sequences(args.ui_prmd_root, selected_exercises=chosen_exercises, verbose=args.verbose)
        samples.extend(ui_samples)
        dataset_stats["ui_prmd"] = ui_stats
    if args.mode in {"combined", "physiome_only", "combined_with_kimore"}:
        physiome_samples, physiome_stats = load_physiome_sequences(args.physiome_root, selected_exercises=chosen_exercises, verbose=args.verbose)
        samples.extend(physiome_samples)
        dataset_stats["physiome"] = physiome_stats
    if args.mode in {"kimore_only", "combined_with_kimore"}:
        kimore_samples, kimore_stats = load_kimore_sequences(args.kimore_root, selected_exercises=chosen_exercises, verbose=args.verbose)
        samples.extend(kimore_samples)
        dataset_stats["kimore"] = kimore_stats

    bundles: list[dict[str, Any]] = []
    dropped: list[dict[str, Any]] = []
    global_feature_names: set[str] = set()
    global_summary_names: set[str] = set()

    for sample in samples:
        if chosen_exercises and sample.exercise_family not in chosen_exercises:
            continue
        if sample.frame_count < args.min_frames:
            dropped.append({"sample_id": sample.sample_id, "reason": "too_few_frames"})
            continue
        profile = get_feature_profile(sample.exercise_family)
        try:
            bundle = extract_feature_bundle(sample, profile)
        except FeatureExtractionError as exc:
            dropped.append({"sample_id": sample.sample_id, "reason": str(exc)})
            continue
        tracking_quality = float(bundle["tracking_quality_score"])
        missing_ratio = float(bundle["missing_ratio"])
        if tracking_quality < args.min_tracking_quality:
            dropped.append({"sample_id": sample.sample_id, "reason": "low_tracking_quality", "tracking_quality": tracking_quality})
            continue
        if missing_ratio > args.max_missing_ratio:
            dropped.append({"sample_id": sample.sample_id, "reason": "too_many_missing_joints", "missing_ratio": missing_ratio})
            continue
        sample.derived_features = bundle["summary_features"]
        sample.tracking_quality_score = tracking_quality
        bundles.append({"sample": sample, **bundle})
        global_feature_names.update(bundle["feature_names"])
        global_summary_names.update(bundle["summary_features"].keys())

    feature_name_list = sorted(global_feature_names)
    summary_name_list = sorted(global_summary_names)
    label_order = resolve_label_order(bundle["sample"].primary_label for bundle in bundles)
    padded = _build_padded_arrays(bundles, feature_name_list, summary_name_list, label_order)

    args.output_dir.mkdir(parents=True, exist_ok=True)
    manifest_path = args.output_dir / f"{args.output_name}_manifest.jsonl"
    metadata_csv_path = args.output_dir / f"{args.output_name}_metadata.csv"
    npz_path = args.output_dir / f"{args.output_name}.npz"
    summary_path = args.output_dir / f"{args.output_name}_summary.json"
    dropped_path = args.output_dir / f"{args.output_name}_dropped.json"

    manifest_rows = []
    for bundle in bundles:
        row = bundle["sample"].to_dict()
        row["primary_label"] = bundle["sample"].primary_label
        manifest_rows.append(row)
    metadata_rows = [
        {
            "sample_id": bundle["sample"].sample_id,
            "source_dataset": bundle["sample"].source_dataset,
            "subject_id": bundle["sample"].subject_id,
            "session_id": bundle["sample"].session_id,
            "exercise_name": bundle["sample"].exercise_name,
            "exercise_family": bundle["sample"].exercise_family,
            "primary_label": bundle["sample"].primary_label,
            "tracking_quality_score": bundle["sample"].tracking_quality_score,
            "frame_count": bundle["sample"].frame_count,
        }
        for bundle in bundles
    ]
    write_jsonl(manifest_path, manifest_rows)
    write_csv(metadata_csv_path, metadata_rows)
    save_npz(npz_path, **padded)
    write_json(summary_path, _build_summary(bundles, dropped, dataset_stats, chosen_exercises, feature_name_list, summary_name_list, label_order))
    write_json(dropped_path, dropped)

    print(f"prepared {len(bundles)} samples")
    print(f"manifest: {manifest_path}")
    print(f"metadata: {metadata_csv_path}")
    print(f"npz: {npz_path}")
    print(f"summary: {summary_path}")
    print(f"dropped: {dropped_path}")


def _build_padded_arrays(
    bundles: list[dict[str, Any]],
    feature_names: list[str],
    summary_names: list[str],
    label_order: list[str],
) -> dict[str, Any]:
    if not bundles:
        return {
            "features": np.zeros((0, 0, 0), dtype=np.float32),
            "lengths": np.zeros((0,), dtype=np.int64),
            "labels": np.zeros((0,), dtype=np.int64),
            "sample_ids": np.asarray([], dtype=object),
            "subject_ids": np.asarray([], dtype=object),
            "session_ids": np.asarray([], dtype=object),
            "source_datasets": np.asarray([], dtype=object),
            "exercise_families": np.asarray([], dtype=object),
            "feature_names": np.asarray(feature_names, dtype=object),
            "summary_features": np.zeros((0, 0), dtype=np.float32),
            "summary_feature_names": np.asarray(summary_names, dtype=object),
            "label_order": np.asarray(label_order, dtype=object),
        }

    max_length = max(bundle["feature_matrix"].shape[0] for bundle in bundles)
    feature_dim = len(feature_names)
    summary_dim = len(summary_names)
    features = np.zeros((len(bundles), max_length, feature_dim), dtype=np.float32)
    lengths = np.zeros((len(bundles),), dtype=np.int64)
    labels = np.zeros((len(bundles),), dtype=np.int64)
    summary_features = np.zeros((len(bundles), summary_dim), dtype=np.float32)

    sample_ids: list[str] = []
    subject_ids: list[str] = []
    session_ids: list[str] = []
    source_datasets: list[str] = []
    exercise_families: list[str] = []

    feature_index = {name: idx for idx, name in enumerate(feature_names)}
    summary_index = {name: idx for idx, name in enumerate(summary_names)}

    for row_index, bundle in enumerate(bundles):
        sample = bundle["sample"]
        matrix = bundle["feature_matrix"]
        local_index = {name: idx for idx, name in enumerate(bundle["feature_names"])}
        aligned_matrix = np.zeros((matrix.shape[0], feature_dim), dtype=np.float32)
        for name, col_index in local_index.items():
            aligned_matrix[:, feature_index[name]] = matrix[:, col_index]
        features[row_index, : matrix.shape[0], :] = aligned_matrix
        lengths[row_index] = matrix.shape[0]
        labels[row_index] = encode_label(sample.primary_label, label_order=label_order)
        for name, value in bundle["summary_features"].items():
            summary_features[row_index, summary_index[name]] = float(value)
        sample_ids.append(sample.sample_id)
        subject_ids.append(sample.subject_id)
        session_ids.append(sample.session_id)
        source_datasets.append(sample.source_dataset)
        exercise_families.append(sample.exercise_family)

    return {
        "features": features,
        "lengths": lengths,
        "labels": labels,
        "sample_ids": np.asarray(sample_ids, dtype=object),
        "subject_ids": np.asarray(subject_ids, dtype=object),
        "session_ids": np.asarray(session_ids, dtype=object),
        "source_datasets": np.asarray(source_datasets, dtype=object),
        "exercise_families": np.asarray(exercise_families, dtype=object),
        "feature_names": np.asarray(feature_names, dtype=object),
        "summary_features": summary_features,
        "summary_feature_names": np.asarray(summary_names, dtype=object),
        "label_order": np.asarray(label_order, dtype=object),
    }


def _build_summary(
    bundles: list[dict[str, Any]],
    dropped: list[dict[str, Any]],
    dataset_stats: dict[str, Any],
    chosen_exercises: set[str] | None,
    feature_names: list[str],
    summary_names: list[str],
    label_order: list[str],
) -> dict[str, Any]:
    source_counts = Counter(bundle["sample"].source_dataset for bundle in bundles)
    exercise_counts = Counter(bundle["sample"].exercise_family for bundle in bundles)
    label_counts = Counter(bundle["sample"].primary_label or "UNLABELED" for bundle in bundles)
    selected = sorted(chosen_exercises) if chosen_exercises else sorted(exercise_counts.keys())
    return {
        "samples_kept": len(bundles),
        "samples_dropped": len(dropped),
        "selected_exercises": selected,
        "label_order": label_order,
        "source_counts": dict(sorted(source_counts.items())),
        "exercise_counts": dict(sorted(exercise_counts.items())),
        "label_counts": dict(sorted(label_counts.items())),
        "feature_count": len(feature_names),
        "summary_feature_count": len(summary_names),
        "dataset_stats": dataset_stats,
    }
