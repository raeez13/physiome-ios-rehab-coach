"""Evaluate a trained GRU/LSTM checkpoint on a prepared validation or test bundle."""

from __future__ import annotations

import argparse
import csv
from pathlib import Path

import numpy as np

from ..utils.io_helpers import write_json
from ..utils.metrics_core import compute_classification_metrics, per_group_breakdown, resolve_label_order
from ..utils.plotting_core import save_confusion_matrix_plot
from .train_runtime import (
    PreparedSequenceDataset,
    choose_device,
    collate_batch,
    load_checkpoint,
    print_dataset_summary,
    require_torch,
    restore_model_from_checkpoint,
    summarize_prepared_dataset,
)

try:
    from torch.utils.data import DataLoader
except ModuleNotFoundError:  # pragma: no cover - dependency guard
    DataLoader = None


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--checkpoint", type=Path, required=True)
    parser.add_argument("--input", type=Path, required=True)
    parser.add_argument("--output-dir", type=Path, default=Path("ml/processed/evaluation"))
    parser.add_argument("--device", type=str, default=None)
    return parser


def main() -> None:
    require_torch()
    parser = build_parser()
    args = parser.parse_args()

    dataset = PreparedSequenceDataset(args.input, labeled_only=True)
    loader = DataLoader(dataset, batch_size=64, shuffle=False, collate_fn=collate_batch)
    device = choose_device(args.device)
    checkpoint = load_checkpoint(args.checkpoint, map_location="cpu")
    checkpoint_labels = resolve_label_order(preferred=checkpoint.get("label_order") or dataset.label_order)
    if dataset.label_order != checkpoint_labels:
        raise SystemExit("Checkpoint label order does not match the prepared evaluation bundle.")
    model = restore_model_from_checkpoint(checkpoint, device)
    input_summary = summarize_prepared_dataset(dataset, "evaluation")
    print_dataset_summary(input_summary)

    all_true: list[np.ndarray] = []
    all_pred: list[np.ndarray] = []
    with __import__("torch").no_grad():
        for batch in loader:
            features = batch["features"].to(device)
            lengths = batch["lengths"].to(device)
            logits = model(features, lengths)
            all_true.append(batch["labels"].detach().cpu().numpy())
            all_pred.append(__import__("torch").argmax(logits, dim=-1).detach().cpu().numpy())

    y_true = np.concatenate(all_true) if all_true else np.asarray([], dtype=np.int64)
    y_pred = np.concatenate(all_pred) if all_pred else np.asarray([], dtype=np.int64)
    metrics = compute_classification_metrics(y_true, y_pred, label_order=dataset.label_order)
    metrics["per_exercise"] = per_group_breakdown(y_true, y_pred, dataset.exercise_families, label_order=dataset.label_order)
    metrics["input_summary"] = input_summary

    args.output_dir.mkdir(parents=True, exist_ok=True)
    write_json(args.output_dir / "evaluation_input_summary.json", input_summary)
    write_json(args.output_dir / "evaluation_metrics.json", metrics)
    with (args.output_dir / "evaluation_metrics.csv").open("w", encoding="utf-8", newline="") as handle:
        writer = csv.writer(handle)
        writer.writerow(["label", "precision", "recall", "f1", "support"])
        for label, payload in metrics["per_class"].items():
            writer.writerow([label, payload["precision"], payload["recall"], payload["f1"], payload["support"]])
    save_confusion_matrix_plot(
        metrics["confusion_matrix"],
        args.output_dir / "evaluation_confusion_matrix.png",
        labels=metrics.get("label_order"),
        title="Evaluation Confusion Matrix",
    )
    print(f"evaluation written to {args.output_dir}")
