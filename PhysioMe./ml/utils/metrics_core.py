"""Dynamic label helpers and classification metrics."""

from __future__ import annotations

from collections import Counter
import re
from typing import Any, Iterable

import numpy as np
from sklearn.metrics import confusion_matrix, precision_recall_fscore_support

DEFAULT_LABEL_ORDER = ["OK", "STRUGGLE", "UNSAFE"]


def normalize_label(value: Any) -> str | None:
    if value is None:
        return None
    text = str(value).strip()
    if not text:
        return None
    token = re.sub(r"[^A-Za-z0-9]+", "_", text).strip("_").upper()
    return token or None


def resolve_label_order(labels: Iterable[Any] | None = None, preferred: list[str] | tuple[str, ...] | None = None) -> list[str]:
    if preferred:
        return _unique_preserving_order(normalize_label(item) for item in preferred)
    discovered = _unique_preserving_order(normalize_label(item) for item in (labels or []))
    if not discovered:
        return list(DEFAULT_LABEL_ORDER)
    defaults = [label for label in DEFAULT_LABEL_ORDER if label in discovered]
    extras = [label for label in discovered if label not in DEFAULT_LABEL_ORDER]
    extras.sort(key=_natural_sort_key)
    return defaults + extras


def encode_label(label: str | None, label_order: list[str] | tuple[str, ...] | None = None) -> int:
    normalized = normalize_label(label)
    if normalized is None:
        return -1
    order = resolve_label_order(preferred=label_order) if label_order else list(DEFAULT_LABEL_ORDER)
    try:
        return order.index(normalized)
    except ValueError:
        return -1


def decode_label(index: int, label_order: list[str] | tuple[str, ...] | None = None) -> str | None:
    order = resolve_label_order(preferred=label_order) if label_order else list(DEFAULT_LABEL_ORDER)
    if index < 0 or index >= len(order):
        return None
    return order[int(index)]


def compute_classification_metrics(
    y_true: np.ndarray,
    y_pred: np.ndarray,
    label_order: list[str] | tuple[str, ...] | None = None,
) -> dict[str, Any]:
    order = resolve_label_order(preferred=label_order)
    if y_true.size == 0:
        return {
            "label_order": order,
            "accuracy": 0.0,
            "macro_precision": 0.0,
            "macro_recall": 0.0,
            "macro_f1": 0.0,
            "support": 0,
            "true_label_counts": {label: 0 for label in order},
            "predicted_label_counts": {label: 0 for label in order},
            "present_labels": [],
            "missing_labels": list(order),
            "label_coverage_count": 0,
            "label_coverage_fraction": 0.0,
            "per_class": {label: {"precision": 0.0, "recall": 0.0, "f1": 0.0, "support": 0} for label in order},
            "confusion_matrix": [[0 for _ in order] for _ in order],
        }

    label_indices = list(range(len(order)))
    precision, recall, f1, support = precision_recall_fscore_support(
        y_true,
        y_pred,
        labels=label_indices,
        zero_division=0,
    )
    matrix = confusion_matrix(y_true, y_pred, labels=label_indices)
    metrics = {
        "label_order": order,
        "accuracy": float((y_true == y_pred).mean()),
        "macro_precision": float(precision.mean()),
        "macro_recall": float(recall.mean()),
        "macro_f1": float(f1.mean()),
        "support": int(y_true.size),
        "true_label_counts": {},
        "predicted_label_counts": {},
        "present_labels": [],
        "missing_labels": [],
        "label_coverage_count": 0,
        "label_coverage_fraction": 0.0,
        "per_class": {},
        "confusion_matrix": matrix.tolist(),
    }
    true_counts = Counter(int(value) for value in y_true.tolist())
    pred_counts = Counter(int(value) for value in y_pred.tolist())
    for index, label in enumerate(order):
        metrics["true_label_counts"][label] = int(true_counts.get(index, 0))
        metrics["predicted_label_counts"][label] = int(pred_counts.get(index, 0))
        metrics["per_class"][label] = {
            "precision": float(precision[index]),
            "recall": float(recall[index]),
            "f1": float(f1[index]),
            "support": int(support[index]),
        }
    metrics["present_labels"] = [label for label in order if metrics["true_label_counts"][label] > 0]
    metrics["missing_labels"] = [label for label in order if metrics["true_label_counts"][label] == 0]
    metrics["label_coverage_count"] = len(metrics["present_labels"])
    metrics["label_coverage_fraction"] = float(len(metrics["present_labels"]) / len(order)) if order else 0.0
    return metrics


def compute_class_weights(labels: np.ndarray, *, num_classes: int) -> np.ndarray:
    valid = labels[labels >= 0]
    if valid.size == 0:
        return np.ones((num_classes,), dtype=np.float32)
    counts = Counter(valid.tolist())
    total = float(sum(counts.values()))
    weights = np.ones((num_classes,), dtype=np.float32)
    for class_index in range(num_classes):
        count = counts.get(class_index)
        if count:
            weights[class_index] = total / (num_classes * float(count))
    return weights


def per_group_breakdown(
    y_true: np.ndarray,
    y_pred: np.ndarray,
    groups: list[str],
    label_order: list[str] | tuple[str, ...] | None = None,
) -> dict[str, Any]:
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
        breakdown[group] = compute_classification_metrics(group_true[mask], group_pred, label_order=label_order)
    return breakdown


def _natural_sort_key(value: str) -> tuple[Any, ...]:
    parts = re.split(r"(\d+)", value)
    key: list[Any] = []
    for part in parts:
        if part.isdigit():
            key.append(int(part))
        elif part:
            key.append(part)
    return tuple(key)


def _unique_preserving_order(values: Iterable[str | None]) -> list[str]:
    seen: set[str] = set()
    ordered: list[str] = []
    for value in values:
        if not value or value in seen:
            continue
        seen.add(value)
        ordered.append(value)
    return ordered
