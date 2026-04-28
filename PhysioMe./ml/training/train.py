"""Train a GRU or LSTM classifier on prepared movement-sequence tensors."""

from __future__ import annotations

from .train_runtime import (
    FocalLoss,
    PreparedSequenceDataset,
    build_model,
    build_parser,
    choose_device,
    collate_batch,
    create_loader,
    load_checkpoint,
    main,
    print_dataset_summary,
    require_torch,
    restore_model_from_checkpoint,
    run_epoch,
    save_metrics_artifacts,
    set_seed,
    summarize_prepared_dataset,
)

__all__ = [
    "FocalLoss",
    "PreparedSequenceDataset",
    "build_model",
    "build_parser",
    "choose_device",
    "collate_batch",
    "create_loader",
    "load_checkpoint",
    "main",
    "print_dataset_summary",
    "require_torch",
    "restore_model_from_checkpoint",
    "run_epoch",
    "save_metrics_artifacts",
    "set_seed",
    "summarize_prepared_dataset",
]


if __name__ == "__main__":
    main()
