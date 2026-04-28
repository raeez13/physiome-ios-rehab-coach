"""Prepare raw sequence sources into train-ready tensors and manifests."""

from __future__ import annotations

from .prepare_dataset_runtime import build_parser, main

__all__ = ["build_parser", "main"]


if __name__ == "__main__":
    main()
