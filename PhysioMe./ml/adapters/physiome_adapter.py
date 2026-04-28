"""Adapter for PhysioMe local exported pose-window JSON files."""

from __future__ import annotations

from collections import Counter
import logging
from pathlib import Path
from typing import Any

import numpy as np

from ..utils.exercise_mapping import get_exercise_family, normalize_exercise_name
from ..utils.feature_extraction import CANONICAL_JOINT_ORDER, normalize_joint_name
from ..utils.io_helpers import load_json
from ..utils.schema import DatasetSourceMetadata, SequenceSample, build_sample_id, normalize_secondary_tags, sanitize_label

LOGGER = logging.getLogger("ml.adapters.physiome")



def load_physiome_sequences(
    root: Path,
    selected_exercises: set[str] | None = None,
    verbose: bool = False,
) -> tuple[list[SequenceSample], dict[str, Any]]:
    """Load PhysioMe pose-window JSON exports into the unified schema."""

    if verbose:
        LOGGER.setLevel(logging.DEBUG)
    stats: dict[str, Any] = {
        "dataset": "PhysioMe",
        "root": str(root),
        "missing_root": False,
        "files_seen": 0,
        "samples_loaded": 0,
        "skipped_files": [],
        "counts_by_exercise": {},
    }
    if not root.exists():
        LOGGER.warning("PhysioMe local root missing: %s", root)
        stats["missing_root"] = True
        return [], stats

    samples: list[SequenceSample] = []
    counts = Counter()
    for path in sorted(root.rglob("*.json")):
        if not path.is_file() or path.name.startswith("."):
            continue
        stats["files_seen"] += 1
        payload = load_json(path)
        if not isinstance(payload, dict):
            stats["skipped_files"].append(str(path))
            continue
        sample = _parse_physiome_json(path, payload)
        if sample is None:
            stats["skipped_files"].append(str(path))
            continue
        if selected_exercises and sample.exercise_family not in selected_exercises:
            continue
        samples.append(sample)
        counts[sample.exercise_family] += 1
    stats["samples_loaded"] = len(samples)
    stats["counts_by_exercise"] = dict(sorted(counts.items()))
    for exercise_name, count in sorted(counts.items()):
        LOGGER.info("[PhysioMe] found %s samples for %s", count, exercise_name)
    return samples, stats



def _parse_physiome_json(path: Path, payload: dict[str, Any]) -> SequenceSample | None:
    flat_keypoints = payload.get("normalizedKeypoints") or payload.get("normalized_keypoints")
    joint_names = payload.get("jointOrder") or payload.get("joint_names") or CANONICAL_JOINT_ORDER
    if not isinstance(flat_keypoints, list) or not joint_names:
        LOGGER.info("[PhysioMe] skipping malformed recording without normalized keypoints: %s", path)
        return None

    normalized_joint_names = [normalize_joint_name(str(name)) for name in joint_names]
    joint_count = len(normalized_joint_names)
    if joint_count == 0:
        return None
    feature_width = 3
    frame_width = joint_count * feature_width
    if len(flat_keypoints) % frame_width != 0:
        LOGGER.info("[PhysioMe] skipping malformed recording with mismatched frame width: %s", path)
        return None

    frame_count = len(flat_keypoints) // frame_width
    sequence = np.asarray(flat_keypoints, dtype=np.float32).reshape((frame_count, joint_count, feature_width))
    confidence_values = sequence[:, :, 2].tolist()
    tracking_quality = _safe_float(payload.get("trackingQualityScore")) or float(np.mean(sequence[:, :, 2]))

    raw_keypoints = payload.get("rawKeypoints") if isinstance(payload.get("rawKeypoints"), list) else None
    exercise_name = normalize_exercise_name(str(payload.get("exerciseName") or payload.get("exercise_name") or path.parent.name))
    exercise_family = get_exercise_family(exercise_name)
    metadata = DatasetSourceMetadata(
        source_dataset="PhysioMe",
        subject_id=str(payload.get("patientId") or payload.get("subjectId") or payload.get("subject_id") or path.parent.name or "unknown_subject"),
        session_id=str(payload.get("sessionId") or payload.get("session_id") or payload.get("recordingId") or path.stem),
        exercise_name=exercise_name,
        exercise_family=exercise_family,
        camera_view=str(payload.get("cameraView") or payload.get("camera_view")) if payload.get("cameraView") or payload.get("camera_view") else None,
        notes=str(payload.get("notes")) if payload.get("notes") else None,
    )
    timestamp_start = _safe_float(payload.get("timestampStart") or payload.get("timestamp_start"))
    timestamp_end = _safe_float(payload.get("timestampEnd") or payload.get("timestamp_end"))
    fps = _safe_float(payload.get("fps"))
    secondary_tags = normalize_secondary_tags(payload.get("secondaryTags") or payload.get("secondary_tags") or [])
    primary_label = sanitize_label(payload.get("label") or payload.get("primaryLabel") or payload.get("primary_label"))
    sample_id = build_sample_id(metadata, timestamp_start)
    notes = metadata.notes
    return SequenceSample(
        sample_id=sample_id,
        metadata=metadata,
        timestamp_start=timestamp_start,
        timestamp_end=timestamp_end,
        fps=fps,
        normalized_keypoints=sequence.tolist(),
        raw_keypoints=raw_keypoints,
        confidence_values=confidence_values,
        derived_features=_extract_payload_features(payload),
        primary_label=primary_label,
        secondary_tags=secondary_tags,
        tracking_quality_score=tracking_quality,
        notes=notes,
        joint_names=normalized_joint_names,
    )



def _extract_payload_features(payload: dict[str, Any]) -> dict[str, Any] | None:
    feature_block = payload.get("derivedFeatures") or payload.get("derived_features")
    if isinstance(feature_block, dict):
        return feature_block
    return None



def _safe_float(value: Any) -> float | None:
    if value is None or value == "":
        return None
    try:
        return float(value)
    except (TypeError, ValueError):
        return None
