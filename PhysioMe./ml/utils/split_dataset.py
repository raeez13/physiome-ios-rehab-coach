"""Create subject-wise train/val/test splits for prepared pose sequence bundles."""

from __future__ import annotations

from .split_dataset_runtime import build_parser, main, summarize_split_distribution, validate_group_disjointness

__all__ = ["build_parser", "main", "summarize_split_distribution", "validate_group_disjointness"]


if __name__ == "__main__":
    main()
