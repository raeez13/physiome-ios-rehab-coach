"""Train a GRU or LSTM classifier on prepared movement-sequence tensors."""

from __future__ import annotations

import argparse
from collections import Counter
import csv
from pathlib import Path
import random
from typing import Any

import numpy as np

from ..utils.io_helpers import load_npz, load_yaml, write_json
from ..utils.metrics_core import DEFAULT_LABEL_ORDER, compute_class_weights, compute_classification_metrics, resolve_label_order
from ..utils.plotting_core import save_confusion_matrix_plot

try:
    import torch
    from torch import nn
    from torch.utils.data import DataLoader, Dataset
except ModuleNotFoundError:  # pragma: no cover - dependency guard
    torch = None
    nn = None
    DataLoader = None
    Dataset = object


class PreparedSequenceDataset(Dataset):
    """Dataset wrapper around prepared NPZ bundles."""

    def __init__(
        self,
        npz_path: Path,
        *,
        labeled_only: bool = True,
        allowed_sources: set[str] | None = None,
    ) -> None:
        require_torch()
        payload = load_npz(npz_path)
        mask = np.ones(payload["features"].shape[0], dtype=bool)
        if labeled_only:
            mask &= payload["labels"] >= 0
        if allowed_sources:
            sources = payload["source_datasets"].astype(str)
            mask &= np.isin(sources, list(allowed_sources))

        self.label_order = resolve_label_order(preferred=payload["label_order"].astype(str).tolist()) if "label_order" in payload else list(DEFAULT_LABEL_ORDER)
        self.features = torch.tensor(payload["features"][mask], dtype=torch.float32)
        self.lengths = torch.tensor(payload["lengths"][mask], dtype=torch.long)
        self.labels = torch.tensor(payload["labels"][mask], dtype=torch.long)
        self.sample_ids = payload["sample_ids"][mask].astype(str).tolist()
        self.subject_ids = payload["subject_ids"][mask].astype(str).tolist()
        self.source_datasets = payload["source_datasets"][mask].astype(str).tolist()
        self.exercise_families = payload["exercise_families"][mask].astype(str).tolist()
        self.feature_names = payload["feature_names"].astype(str).tolist()
        self.summary_features = torch.tensor(payload["summary_features"][mask], dtype=torch.float32)
        self.summary_feature_names = payload["summary_feature_names"].astype(str).tolist()
        if self.features.shape[0] == 0:
            raise SystemExit(f"No usable labeled samples remain in {npz_path}. Check labels and filters.")

    def __len__(self) -> int:
        return int(self.features.shape[0])

    def __getitem__(self, index: int) -> dict[str, Any]:
        return {
            "features": self.features[index],
            "lengths": self.lengths[index],
            "labels": self.labels[index],
            "sample_id": self.sample_ids[index],
            "exercise_family": self.exercise_families[index],
            "source_dataset": self.source_datasets[index],
        }


if nn is not None:
    class FocalLoss(nn.Module):
        """Multi-class focal loss with optional per-class weighting."""

        def __init__(self, alpha: torch.Tensor | None = None, gamma: float = 2.0) -> None:
            super().__init__()
            self.alpha = alpha
            self.gamma = gamma

        def forward(self, logits: torch.Tensor, targets: torch.Tensor) -> torch.Tensor:
            ce = nn.functional.cross_entropy(logits, targets, reduction="none", weight=self.alpha)
            probabilities = torch.softmax(logits, dim=-1)
            pt = probabilities.gather(1, targets.unsqueeze(1)).squeeze(1)
            return (((1.0 - pt) ** self.gamma) * ce).mean()
else:  # pragma: no cover - dependency guard
    class FocalLoss:  # type: ignore[override]
        def __init__(self, *args, **kwargs) -> None:
            require_torch()


def require_torch() -> None:
    if torch is None or nn is None or DataLoader is None:
        raise SystemExit("PyTorch is not installed. Install torch before training or evaluation.")


def build_model(model_type: str, input_size: int, config: dict[str, Any], num_classes: int) -> nn.Module:
    model_type = model_type.lower()
    kwargs = {
        "input_size": input_size,
        "hidden_size": int(config.get("hidden_size", 128)),
        "num_layers": int(config.get("num_layers", 2)),
        "num_classes": num_classes,
        "dropout": float(config.get("dropout", 0.2)),
        "bidirectional": bool(config.get("bidirectional", True)),
    }
    if model_type == "gru":
        from ..models.gru_classifier import GRUSequenceClassifier

        return GRUSequenceClassifier(**kwargs)
    if model_type == "lstm":
        from ..models.lstm_classifier import LSTMSequenceClassifier

        return LSTMSequenceClassifier(**kwargs)
    raise SystemExit(f"Unsupported model type: {model_type}")


def collate_batch(batch: list[dict[str, Any]]) -> dict[str, Any]:
    return {
        "features": torch.stack([item["features"] for item in batch], dim=0),
        "lengths": torch.stack([item["lengths"] for item in batch], dim=0),
        "labels": torch.stack([item["labels"] for item in batch], dim=0),
        "sample_ids": [item["sample_id"] for item in batch],
        "exercise_families": [item["exercise_family"] for item in batch],
        "source_datasets": [item["source_dataset"] for item in batch],
    }


def create_loader(npz_path: Path, batch_size: int, shuffle: bool, allowed_sources: set[str] | None = None) -> tuple[PreparedSequenceDataset, DataLoader]:
    dataset = PreparedSequenceDataset(npz_path, labeled_only=True, allowed_sources=allowed_sources)
    loader = DataLoader(dataset, batch_size=batch_size, shuffle=shuffle, collate_fn=collate_batch)
    return dataset, loader


def summarize_prepared_dataset(dataset: PreparedSequenceDataset, split_name: str) -> dict[str, Any]:
    label_counts = Counter(int(value) for value in dataset.labels.cpu().numpy().tolist())
    samples = len(dataset)
    subject_ids = [str(value) for value in dataset.subject_ids]
    unique_subjects = sorted(set(subject_ids))
    subject_label_lookup: dict[str, int] = {}
    for subject_id, label_value in zip(subject_ids, dataset.labels.cpu().numpy().tolist()):
        subject_label_lookup.setdefault(subject_id, int(label_value))
    subject_counts_by_label = Counter(subject_label_lookup.values())
    label_count_map = {label: int(label_counts.get(index, 0)) for index, label in enumerate(dataset.label_order)}
    summary = {
        "split": split_name,
        "samples": samples,
        "subject_count": len(unique_subjects),
        "label_counts": label_count_map,
        "label_percentages": {
            label: float(count / samples) if samples else 0.0
            for label, count in label_count_map.items()
        },
        "subject_counts_by_label": {
            dataset.label_order[index]: int(subject_counts_by_label.get(index, 0))
            for index in range(len(dataset.label_order))
        },
        "present_labels": [label for label, count in label_count_map.items() if count > 0],
        "missing_labels": [label for label, count in label_count_map.items() if count == 0],
        "source_counts": dict(sorted(Counter(dataset.source_datasets).items())),
        "exercise_counts": dict(sorted(Counter(dataset.exercise_families).items())),
    }
    return summary


def print_dataset_summary(summary: dict[str, Any]) -> None:
    print(
        f"{summary['split']} split: {summary['samples']} samples, "
        f"{summary['subject_count']} subjects, missing_labels={summary['missing_labels']}"
    )
    print(f"{summary['split']} label counts: {summary['label_counts']}")


def choose_device(preferred: str | None = None):
    require_torch()
    if preferred:
        return torch.device(preferred)
    if torch.cuda.is_available():
        return torch.device("cuda")
    return torch.device("cpu")


def set_seed(seed: int) -> None:
    random.seed(seed)
    np.random.seed(seed)
    if torch is not None:
        torch.manual_seed(seed)
        if torch.cuda.is_available():
            torch.cuda.manual_seed_all(seed)


def run_epoch(model, loader, optimizer, loss_fn, device, train_mode: bool) -> tuple[float, np.ndarray, np.ndarray]:
    model.train(train_mode)
    losses: list[float] = []
    all_true: list[np.ndarray] = []
    all_pred: list[np.ndarray] = []
    context = torch.enable_grad() if train_mode else torch.no_grad()
    with context:
        for batch in loader:
            features = batch["features"].to(device)
            lengths = batch["lengths"].to(device)
            labels = batch["labels"].to(device)
            logits = model(features, lengths)
            loss = loss_fn(logits, labels)
            if train_mode:
                optimizer.zero_grad()
                loss.backward()
                optimizer.step()
            losses.append(float(loss.item()))
            all_true.append(labels.detach().cpu().numpy())
            all_pred.append(torch.argmax(logits, dim=-1).detach().cpu().numpy())
    y_true = np.concatenate(all_true) if all_true else np.asarray([], dtype=np.int64)
    y_pred = np.concatenate(all_pred) if all_pred else np.asarray([], dtype=np.int64)
    return float(np.mean(losses)) if losses else 0.0, y_true, y_pred


def save_metrics_artifacts(metrics: dict[str, Any], output_dir: Path, stem: str) -> None:
    output_dir.mkdir(parents=True, exist_ok=True)
    json_path = output_dir / f"{stem}_metrics.json"
    csv_path = output_dir / f"{stem}_metrics.csv"
    write_json(json_path, metrics)
    with csv_path.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.writer(handle)
        writer.writerow(["label", "precision", "recall", "f1", "support"])
        for label, payload in metrics["per_class"].items():
            writer.writerow([label, payload["precision"], payload["recall"], payload["f1"], payload["support"]])
    save_confusion_matrix_plot(metrics["confusion_matrix"], output_dir / f"{stem}_confusion_matrix.png", labels=metrics.get("label_order"))


def load_checkpoint(path: Path, map_location: str | None = None) -> dict[str, Any]:
    require_torch()
    return torch.load(path, map_location=map_location or "cpu", weights_only=False)


def restore_model_from_checkpoint(checkpoint: dict[str, Any], device) -> nn.Module:
    require_torch()
    label_order = resolve_label_order(preferred=checkpoint.get("label_order") or DEFAULT_LABEL_ORDER)
    model = build_model(checkpoint["model_type"], int(checkpoint["input_size"]), checkpoint["model_config"], num_classes=len(label_order))
    model.load_state_dict(checkpoint["model_state_dict"])
    model.to(device)
    model.eval()
    return model


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", type=Path, default=Path("ml/training/config.yaml"))
    parser.add_argument("--train-npz", type=Path, default=None)
    parser.add_argument("--val-npz", type=Path, default=None)
    parser.add_argument("--output-dir", type=Path, default=None)
    parser.add_argument("--device", type=str, default=None)
    return parser


def main() -> None:
    require_torch()
    parser = build_parser()
    args = parser.parse_args()
    config = load_yaml(args.config)
    set_seed(int(config.get("seed", 42)))

    data_config = _resolve_data_config(config)
    train_npz = args.train_npz or Path(data_config["train_npz"])
    val_npz = args.val_npz or Path(data_config["val_npz"])
    output_dir = args.output_dir or Path(data_config["output_dir"])
    output_dir.mkdir(parents=True, exist_ok=True)

    training_mode = str(config.get("training", {}).get("mode", "labeled_only"))
    allowed_sources = None
    if training_mode == "bootstrap_then_finetune":
        # Bootstrap sequences are useful for movement representation, but without a
        # trusted OK/STRUGGLE/UNSAFE label they must not contribute supervised loss.
        print("training mode: bootstrap_then_finetune")
        print("note: unlabeled bootstrap sequences are excluded from supervised loss and only labeled sequences are used here")
    elif training_mode != "labeled_only":
        raise SystemExit(f"Unsupported training mode: {training_mode}")

    batch_size = int(config["training"].get("batch_size", 32))
    train_dataset, train_loader = create_loader(train_npz, batch_size=batch_size, shuffle=True, allowed_sources=allowed_sources)
    val_dataset, val_loader = create_loader(val_npz, batch_size=batch_size, shuffle=False, allowed_sources=allowed_sources)
    if train_dataset.label_order != val_dataset.label_order:
        raise SystemExit("Train and validation label orders do not match. Re-run prepare/split so both bundles share the same label order.")

    split_trace = {
        "train": summarize_prepared_dataset(train_dataset, "train"),
        "val": summarize_prepared_dataset(val_dataset, "val"),
    }
    print_dataset_summary(split_trace["train"])
    print_dataset_summary(split_trace["val"])
    write_json(output_dir / "split_trace.json", split_trace)

    input_size = int(train_dataset.features.shape[-1])
    model_type = str(config["model"].get("type", "gru"))
    model = build_model(model_type, input_size, config["model"], num_classes=len(train_dataset.label_order))
    device = choose_device(args.device)
    model.to(device)

    weights = None
    if str(config["training"].get("class_weighting", "balanced")) == "balanced":
        weights = torch.tensor(
            compute_class_weights(train_dataset.labels.cpu().numpy(), num_classes=len(train_dataset.label_order)),
            dtype=torch.float32,
            device=device,
        )

    loss_name = str(config["training"].get("loss", "cross_entropy")).lower()
    if loss_name == "focal":
        loss_fn = FocalLoss(alpha=weights, gamma=float(config["training"].get("focal_gamma", 2.0)))
    else:
        loss_fn = nn.CrossEntropyLoss(weight=weights)

    optimizer = torch.optim.AdamW(
        model.parameters(),
        lr=float(config["training"].get("learning_rate", 1e-3)),
        weight_decay=float(config["training"].get("weight_decay", 1e-4)),
    )

    best_macro_f1 = -1.0
    patience = int(config["training"].get("patience", 8))
    patience_left = patience
    epochs = int(config["training"].get("epochs", 40))
    history: list[dict[str, Any]] = []

    for epoch in range(1, epochs + 1):
        train_loss, train_true, train_pred = run_epoch(model, train_loader, optimizer, loss_fn, device, True)
        val_loss, val_true, val_pred = run_epoch(model, val_loader, optimizer, loss_fn, device, False)
        train_metrics = compute_classification_metrics(train_true, train_pred, label_order=train_dataset.label_order)
        val_metrics = compute_classification_metrics(val_true, val_pred, label_order=train_dataset.label_order)
        history.append(
            {
                "epoch": epoch,
                "train_loss": train_loss,
                "val_loss": val_loss,
                "train_accuracy": train_metrics["accuracy"],
                "val_accuracy": val_metrics["accuracy"],
                "train_macro_f1": train_metrics["macro_f1"],
                "val_macro_f1": val_metrics["macro_f1"],
            }
        )
        print(
            f"epoch {epoch:02d} train_loss={train_loss:.4f} val_loss={val_loss:.4f} "
            f"train_macro_f1={train_metrics['macro_f1']:.4f} val_macro_f1={val_metrics['macro_f1']:.4f}"
        )
        if val_metrics["macro_f1"] > best_macro_f1:
            best_macro_f1 = val_metrics["macro_f1"]
            patience_left = patience
            checkpoint = {
                "model_state_dict": model.state_dict(),
                "model_type": model_type,
                "model_config": dict(config["model"]),
                "feature_names": train_dataset.feature_names,
                "summary_feature_names": train_dataset.summary_feature_names,
                "label_order": train_dataset.label_order,
                "sequence_length": int(train_dataset.features.shape[1]),
                "input_size": input_size,
                "training_config": config,
                "metrics": val_metrics,
                "data_summaries": split_trace,
            }
            torch.save(checkpoint, output_dir / "best_model.pt")
            best_val_payload = dict(val_metrics)
            best_val_payload["input_summary"] = split_trace["val"]
            save_metrics_artifacts(best_val_payload, output_dir, "best_val")
        else:
            patience_left -= 1
            if patience_left <= 0:
                print("early stopping triggered")
                break

    write_json(output_dir / "training_history.json", history)
    with (output_dir / "training_history.csv").open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(history[0].keys()) if history else ["epoch"])
        writer.writeheader()
        writer.writerows(history)
    print(f"best checkpoint saved to {output_dir / 'best_model.pt'}")


def _resolve_data_config(config: dict[str, Any]) -> dict[str, Any]:
    data = dict(config.get("data", {}))
    active_profile = str(config.get("active_profile", "")).strip()
    profile_block = config.get("data_profiles", {})
    if active_profile and isinstance(profile_block, dict) and isinstance(profile_block.get(active_profile), dict):
        data.update(profile_block[active_profile])
    return data
