"""Inspect raw UI-PRMD, PhysioMe, and KIMORE dataset folders."""

from __future__ import annotations

from .inspect_dataset_runtime import build_parser, main

__all__ = ["build_parser", "main"]


if __name__ == "__main__":
    main()
