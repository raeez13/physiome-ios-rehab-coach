"""Inspect raw UI-PRMD, PhysioMe, and KIMORE dataset folders."""

from __future__ import annotations

import argparse
from collections import Counter
from pathlib import Path
from typing import Any

from ..adapters import load_kimore_sequences, load_physiome_sequences, load_ui_prmd_sequences
from .dataset_runtime_common import EXERCISE_PRESETS, INSPECT_DATASET_CHOICES, selected_exercises
from .io_helpers import configure_logging, write_json


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dataset", choices=INSPECT_DATASET_CHOICES, default="all")
    parser.add_argument("--ui-prmd-root", type=Path, default=Path("ml/datasets/ui_prmd"))
    parser.add_argument("--physiome-root", type=Path, default=Path("ml/datasets/physiome_local"))
    parser.add_argument("--kimore-root", type=Path, default=Path("ml/datasets/kimore"))
    parser.add_argument("--exercise-profile", choices=sorted(EXERCISE_PRESETS), default=None)
    parser.add_argument("--exercise", action="append", default=[])
    parser.add_argument("--output-json", type=Path, default=Path("ml/processed/inspect_summary.json"))
    parser.add_argument("--verbose", action="store_true")
    return parser


def main() -> None:
    parser = build_parser()
    args = parser.parse_args()
    configure_logging(args.verbose)

    chosen_exercises = selected_exercises(args.exercise_profile, args.exercise)
    all_samples = []
    summaries: dict[str, Any] = {}

    if args.dataset in {"all", "ui_prmd"}:
        ui_samples, ui_stats = load_ui_prmd_sequences(args.ui_prmd_root, selected_exercises=chosen_exercises, verbose=args.verbose)
        all_samples.extend(ui_samples)
        summaries["ui_prmd"] = _summarize_samples(ui_samples, ui_stats)
    if args.dataset in {"all", "physiome"}:
        physiome_samples, physiome_stats = load_physiome_sequences(args.physiome_root, selected_exercises=chosen_exercises, verbose=args.verbose)
        all_samples.extend(physiome_samples)
        summaries["physiome"] = _summarize_samples(physiome_samples, physiome_stats)
    if args.dataset in {"all", "kimore"}:
        kimore_samples, kimore_stats = load_kimore_sequences(args.kimore_root, selected_exercises=chosen_exercises, verbose=args.verbose)
        all_samples.extend(kimore_samples)
        summaries["kimore"] = _summarize_samples(kimore_samples, kimore_stats)

    summaries["combined"] = _summarize_samples(all_samples, {"dataset": "combined"})
    write_json(args.output_json, summaries)
    _print_summary(summaries)
    print(f"inspection summary written to {args.output_json}")


def _summarize_samples(samples: list[Any], stats: dict[str, Any]) -> dict[str, Any]:
    by_exercise = Counter(sample.exercise_family for sample in samples)
    by_label = Counter(sample.primary_label or "UNLABELED" for sample in samples)
    subjects = sorted({sample.subject_id for sample in samples})
    metadata_fields: set[str] = set(stats.get("metadata_fields_detected", []))
    for sample in samples:
        if isinstance(sample.derived_features, dict):
            metadata_fields.update(sample.derived_features.keys())
    labeled = sum(1 for sample in samples if sample.primary_label is not None)
    return {
        "dataset": stats.get("dataset"),
        "root": stats.get("root"),
        "missing_root": stats.get("missing_root", False),
        "files_seen": stats.get("files_seen", 0),
        "usable_sequences": len(samples),
        "subjects": len(subjects),
        "exercise_count": len(by_exercise),
        "counts_by_exercise": dict(sorted(by_exercise.items())),
        "counts_by_label": dict(sorted(by_label.items())),
        "labeled_samples": labeled,
        "unlabeled_samples": len(samples) - labeled,
        "metadata_fields_detected": sorted(metadata_fields),
        "skipped_files": stats.get("skipped_files", []),
        "counts_by_subject": dict(sorted(Counter(sample.subject_id for sample in samples).items())),
    }


def _print_summary(summaries: dict[str, Any]) -> None:
    for name, summary in summaries.items():
        print(f"\n[{name}]")
        print(f"usable sequences: {summary.get('usable_sequences', 0)}")
        print(f"subjects: {summary.get('subjects', 0)}")
        print(f"exercise count: {summary.get('exercise_count', 0)}")
        print(f"labeled: {summary.get('labeled_samples', 0)}")
        print(f"unlabeled: {summary.get('unlabeled_samples', 0)}")
        if summary.get("missing_root"):
            print("root missing")
        print(f"counts by exercise: {summary.get('counts_by_exercise', {})}")
        print(f"counts by label: {summary.get('counts_by_label', {})}")
        print(f"metadata fields detected: {summary.get('metadata_fields_detected', [])}")
        top_subjects = dict(list(summary.get("counts_by_subject", {}).items())[:10])
        print(f"counts by subject (first 10): {top_subjects}")
        skipped = summary.get("skipped_files", [])
        if skipped:
            print(f"skipped files: {len(skipped)}")
