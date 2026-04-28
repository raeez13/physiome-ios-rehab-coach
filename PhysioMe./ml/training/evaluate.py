"""Evaluate a trained GRU/LSTM checkpoint on a prepared validation or test bundle."""

from __future__ import annotations

from .evaluate_runtime import build_parser, main

__all__ = ["build_parser", "main"]


if __name__ == "__main__":
    main()
