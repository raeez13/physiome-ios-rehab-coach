"""Plotting helpers for evaluation artifacts."""

from __future__ import annotations

import os
from pathlib import Path
from tempfile import gettempdir

os.environ.setdefault("MPLCONFIGDIR", str(Path(gettempdir()) / "physiome-ml-mpl"))

import matplotlib.pyplot as plt
import numpy as np

from .schema import LABEL_ORDER


def save_confusion_matrix_plot(matrix: list[list[int]], output_path: Path, title: str = "Confusion Matrix") -> None:
    """Render and save a confusion matrix image."""

    array = np.asarray(matrix, dtype=np.int32)
    figure, axis = plt.subplots(figsize=(5, 4))
    image = axis.imshow(array, cmap="Blues")
    axis.set_xticks(range(len(LABEL_ORDER)))
    axis.set_yticks(range(len(LABEL_ORDER)))
    axis.set_xticklabels(LABEL_ORDER)
    axis.set_yticklabels(LABEL_ORDER)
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
