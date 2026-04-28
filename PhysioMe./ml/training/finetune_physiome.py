"""Fine-tune a base GRU/LSTM checkpoint on labeled PhysioMe windows only."""

from __future__ import annotations

import argparse
import csv
from pathlib import Path
from typing import Any

from ..utils.io_helpers import load_yaml, write_json
from ..utils.metrics import compute_classification_metrics, compute_class_weights
from .train import FocalLoss, build_model, choose_device, collate_batch, create_loader, load_checkpoint, require_torch, restore_model_from_checkpoint, run_epoch, save_metrics_artifacts, set_seed

try:
    import torch
    from torch import nn
except ModuleNotFoundError:  # pragma: no cover - dependency guard
    torch = None
    nn = None



def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base-checkpoint", type=Path, required=True)
    parser.add_argument("--train-npz", type=Path, required=True)
    parser.add_argument("--val-npz", type=Path, required=True)
    parser.add_argument("--config", type=Path, default=Path("ml/training/config.yaml"))
    parser.add_argument("--output-dir", type=Path, default=Path("ml/models/runs/physiome_tuned"))
    parser.add_argument("--device", type=str, default=None)
    return parser



def main() -> None:
    require_torch()
    parser = build_parser()
    args = parser.parse_args()
    config = load_yaml(args.config)
    set_seed(int(config.get("seed", 42)))
    args.output_dir.mkdir(parents=True, exist_ok=True)

    checkpoint = load_checkpoint(args.base_checkpoint, map_location="cpu")
    device = choose_device(args.device)
    model = restore_model_from_checkpoint(checkpoint, device)
    model.train()

    batch_size = int(config.get("finetune", {}).get("batch_size", config.get("training", {}).get("batch_size", 16)))
    train_dataset, train_loader = create_loader(args.train_npz, batch_size=batch_size, shuffle=True, allowed_sources={"PhysioMe"})
    val_dataset, val_loader = create_loader(args.val_npz, batch_size=batch_size, shuffle=False, allowed_sources={"PhysioMe"})

    class_weighting = str(config.get("finetune", {}).get("class_weighting", "balanced"))
    weights = None
    if class_weighting == "balanced":
        weights = torch.tensor(compute_class_weights(train_dataset.labels.cpu().numpy()), dtype=torch.float32, device=device)

    loss_name = str(config.get("finetune", {}).get("loss", "cross_entropy")).lower()
    if loss_name == "focal":
        loss_fn = FocalLoss(alpha=weights, gamma=float(config.get("finetune", {}).get("focal_gamma", 2.0)))
    else:
        loss_fn = nn.CrossEntropyLoss(weight=weights)

    optimizer = torch.optim.AdamW(
        model.parameters(),
        lr=float(config.get("finetune", {}).get("learning_rate", 3e-4)),
        weight_decay=float(config.get("finetune", {}).get("weight_decay", 1e-4)),
    )

    epochs = int(config.get("finetune", {}).get("epochs", 20))
    patience = int(config.get("finetune", {}).get("patience", 5))
    patience_left = patience
    best_macro_f1 = -1.0
    history: list[dict[str, Any]] = []

    for epoch in range(1, epochs + 1):
        train_loss, train_true, train_pred = run_epoch(model, train_loader, optimizer, loss_fn, device, True)
        val_loss, val_true, val_pred = run_epoch(model, val_loader, optimizer, loss_fn, device, False)
        train_metrics = compute_classification_metrics(train_true, train_pred)
        val_metrics = compute_classification_metrics(val_true, val_pred)
        history.append(
            {
                "epoch": epoch,
                "train_loss": train_loss,
                "val_loss": val_loss,
                "train_macro_f1": train_metrics["macro_f1"],
                "val_macro_f1": val_metrics["macro_f1"],
            }
        )
        print(
            f"finetune epoch {epoch:02d} train_loss={train_loss:.4f} val_loss={val_loss:.4f} "
            f"train_macro_f1={train_metrics['macro_f1']:.4f} val_macro_f1={val_metrics['macro_f1']:.4f}"
        )
        if val_metrics["macro_f1"] > best_macro_f1:
            best_macro_f1 = val_metrics["macro_f1"]
            patience_left = patience
            tuned_checkpoint = dict(checkpoint)
            tuned_checkpoint["model_state_dict"] = model.state_dict()
            tuned_checkpoint["metrics"] = val_metrics
            tuned_checkpoint["finetuned_on"] = "PhysioMe"
            torch.save(tuned_checkpoint, args.output_dir / "best_model.pt")
            save_metrics_artifacts(val_metrics, args.output_dir, "best_val")
        else:
            patience_left -= 1
            if patience_left <= 0:
                print("fine-tuning early stopping triggered")
                break

    write_json(args.output_dir / "finetune_history.json", history)
    with (args.output_dir / "finetune_history.csv").open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=list(history[0].keys()) if history else ["epoch"])
        writer.writeheader()
        writer.writerows(history)
    print(f"fine-tuned checkpoint saved to {args.output_dir / 'best_model.pt'}")


if __name__ == "__main__":
    main()
