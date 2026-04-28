"""Classification metrics and label helpers."""

from __future__ import annotations

from collections import Counter
from typing import Any

import numpy as np
from sklearn.metrics import confusion_matrix, precision_recall_fscore_support

from .schema import LABEL_ORDER


LABEL_TO_INDEX = {label: index for index, label in enumerate(LABEL_ORDER)}
INDEX_TO_LABEL = {index: label for label, index in LABEL_TO_INDEX.items()}


def encode_label(label: str | None) -> int:
    """Encode a string label into the fixed class index."""

    if label is None:
        return -1
    return LABEL_TO_INDEX.get(label.upper(), -1)


def decode_label(index: int) -> str | None:
    """Decode a class index into a string label."""

    return INDEX_TO_LABEL.get(int(index))


def compute_classification_metrics(y_true: np.ndarray, y_pred: np.ndarray) -> dict[str, Any]:
    """Return accuracy, macro metrics, per-class metrics, and a confusion matrix."""

    if y_true.size == 0:
        return {
            "accuracy": 0.0,
            "macro_precision": 0.0,
            "macro_recall": 0.0,
            "macro_f1": 0.0,
            "support": 0,
            "per_class": {label: {"precision": 0.0, "recall": 0.0, "f1": 0.0, "support": 0} for label in LABEL_ORDER},
            "confusion_matrix": [[0 for _ in LABEL_ORDER] for _ in LABEL_ORDER],
        }

    precision, recall, f1, support = precision_recall_fscore_support(
        y_true,
        y_pred,
        labels=list(range(len(LABEL_ORDER))),
        zero_division=0,
    )
    matrix = confusion_matrix(y_true, y_pred, labels=list(range(len(LABEL_ORDER))))
    metrics = {
        "accuracy": float((y_true == y_pred).mean()),
        "macro_precision": float(precision.mean()),
        "macro_recall": float(recall.mean()),
        "macro_f1": float(f1.mean()),
        "support": int(y_true.size),
        "per_class": {},
        "confusion_matrix": matrix.tolist(),
    }
    for index, label in enumerate(LABEL_ORDER):
        metrics["per_class"][label] = {
            "precision": float(precision[index]),
            "recall": float(recall[index]),
            "f1": float(f1[index]),
            "support": int(support[index]),
        }
    return metrics


def compute_class_weights(labels: np.ndarray) -> np.ndarray:
    """Compute inverse-frequency class weights for the fixed label set."""

    valid = labels[labels >= 0]
    if valid.size == 0:
        return np.ones((len(LABEL_ORDER),), dtype=np.float32)
    counts = Counter(valid.tolist())
    total = float(sum(counts.values()))
    weights = np.ones((len(LABEL_ORDER),), dtype=np.float32)
    for class_index in range(len(LABEL_ORDER)):
        count = counts.get(class_index)
        if count:
            weights[class_index] = total / (len(LABEL_ORDER) * float(count))
    return weights


def per_group_breakdown(y_true: np.ndarray, y_pred: np.ndarray, groups: list[str]) -> dict[str, Any]:
    """Return classification metrics grouped by an arbitrary metadata key."""

    breakdown: dict[str, Any] = {}
    for group in sorted(set(groups)):
        indices = [index for index, value in enumerate(groups) if value == group]
        if not indices:
            continue
        group_true = y_true[indices]
        mask = group_true >= 0
        if not np.any(mask):
            continue
        group_pred = y_pred[indices][mask]
        breakdown[group] = compute_classification_metrics(group_true[mask], group_pred)
    return breakdown
