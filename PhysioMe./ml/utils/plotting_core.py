"""Plotting helpers for evaluation artifacts."""

from __future__ import annotations

import os
from pathlib import Path
from tempfile import gettempdir

os.environ.setdefault("MPLCONFIGDIR", str(Path(gettempdir()) / "physiome-ml-mpl"))

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np

from .metrics_core import DEFAULT_LABEL_ORDER, resolve_label_order


def save_confusion_matrix_plot(
    matrix: list[list[int]],
    output_path: Path,
    labels: list[str] | tuple[str, ...] | None = None,
    title: str = "Confusion Matrix",
) -> None:
    """Render and save a confusion matrix image."""

    ordered_labels = resolve_label_order(preferred=labels) if labels else list(DEFAULT_LABEL_ORDER)
    array = np.asarray(matrix, dtype=np.int32)
    size = max(4.0, 0.75 * len(ordered_labels))
    figure, axis = plt.subplots(figsize=(size + 1.0, size))
    image = axis.imshow(array, cmap="Blues")
    axis.set_xticks(range(len(ordered_labels)))
    axis.set_yticks(range(len(ordered_labels)))
    axis.set_xticklabels(ordered_labels, rotation=45, ha="right")
    axis.set_yticklabels(ordered_labels)
    axis.set_xlabel("Predicted")
    axis.set_ylabel("True")
    axis.set_title(title)
    for row in range(array.shape[0]):
        for col in range(array.shape[1]):
            axis.text(col, row, str(array[row, col]), ha="center", va="center", color="black")
    figure.colorbar(image, ax=axis, fraction=0.046, pad=0.04)
    figure.tight_layout()
    output_path.parent.mkdir(parents=True, exist_ok=True)
    figure.savefig(output_path, dpi=200)
    plt.close(figure)
