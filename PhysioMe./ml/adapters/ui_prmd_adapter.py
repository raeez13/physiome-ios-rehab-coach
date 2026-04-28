"""Local-folder adapter for the UI-PRMD bootstrap source used by PhysioMe."""

from __future__ import annotations

from collections import Counter
import csv
import logging
from pathlib import Path
import re
from typing import Any

import numpy as np

from ..utils.feature_extraction import CANONICAL_JOINT_ORDER
from ..utils.schema import DatasetSourceMetadata, SequenceSample, build_sample_id

LOGGER = logging.getLogger("ml.adapters.ui_prmd")

# Kinect v2 25-joint skeleton indices used by the local UI-PRMD copy.
_KINECT_TO_CANONICAL = {
    0: "mid_hip",
    2: "neck",
    3: "nose",
    4: "left_shoulder",
    5: "left_elbow",
    6: "left_wrist",
    8: "right_shoulder",
    9: "right_elbow",
    10: "right_wrist",
    12: "left_hip",
    13: "left_knee",
    14: "left_ankle",
    16: "right_hip",
    17: "right_knee",
    18: "right_ankle",
}

# Only exercise types 1 and 5 overlap cleanly with the current v1 PhysioMe set.
_EXERCISE_TYPE_MAP = {
    "exercise type 1": ("arm_raise", "arm_raise"),
    "exercise type 2": ("unsupported_ui_prmd_type_2", "unsupported_ui_prmd_type_2"),
    "exercise type 3": ("unsupported_ui_prmd_type_3", "unsupported_ui_prmd_type_3"),
    "exercise type 4": ("unsupported_ui_prmd_type_4", "unsupported_ui_prmd_type_4"),
    "exercise type 5": ("deep_squat", "deep_squat"),
}



def load_ui_prmd_sequences(
    root: Path,
    selected_exercises: set[str] | None = None,
    verbose: bool = False,
) -> tuple[list[SequenceSample], dict[str, Any]]:
    """Load the local UI-PRMD copy from Kinect `.skeleton` files plus score CSVs."""

    if verbose:
        LOGGER.setLevel(logging.DEBUG)

    layout = _resolve_layout(root)
    stats: dict[str, Any] = {
        "dataset": "UI-PRMD",
        "root": str(root),
        "resolved_skeleton_root": str(layout["skeleton_root"]) if layout["skeleton_root"] else None,
        "missing_root": layout["skeleton_root"] is None,
        "files_seen": 0,
        "samples_loaded": 0,
        "skipped_files": [],
        "counts_by_exercise": {},
        "unsupported_exercise_type_counts": {},
    }
    if layout["skeleton_root"] is None:
        LOGGER.warning("UI-PRMD root missing or no .skeleton files found: %s", root)
        return [], stats

    score_lookup = _load_score_lookup(layout["scores_csv"])
    samples: list[SequenceSample] = []
    counts = Counter()
    unsupported_counts = Counter()

    for path in sorted(layout["skeleton_root"].glob("*.skeleton")):
        stats["files_seen"] += 1
        sample = _parse_skeleton_file(path, score_lookup)
        if sample is None:
            stats["skipped_files"].append(str(path))
            continue
        if sample.exercise_family.startswith("unsupported_ui_prmd_type_"):
            unsupported_counts[sample.exercise_family] += 1
        if selected_exercises and sample.exercise_family not in selected_exercises:
            continue
        samples.append(sample)
        counts[sample.exercise_family] += 1

    stats["samples_loaded"] = len(samples)
    stats["counts_by_exercise"] = dict(sorted(counts.items()))
    stats["unsupported_exercise_type_counts"] = dict(sorted(unsupported_counts.items()))
    for exercise_name, count in sorted(counts.items()):
        LOGGER.info("[UI-PRMD] found %s samples for %s", count, exercise_name)
    if unsupported_counts:
        LOGGER.info("[UI-PRMD] unsupported exercise types present: %s", dict(sorted(unsupported_counts.items())))
    return samples, stats



def _resolve_layout(root: Path) -> dict[str, Path | None]:
    candidates = [root]
    if (root / "Stroke Rehabilitation Exercise Data").exists():
        candidates.insert(0, root / "Stroke Rehabilitation Exercise Data")

    for candidate in candidates:
        skeleton_root = candidate / "KINECT_Skeleton_Data"
        scores_csv = candidate / "Participants_with_Performance_Scores.csv"
        info_csv = candidate / "Participants_Information.csv"
        if skeleton_root.exists() and any(skeleton_root.glob("*.skeleton")):
            return {
                "skeleton_root": skeleton_root,
                "scores_csv": scores_csv if scores_csv.exists() else None,
                "info_csv": info_csv if info_csv.exists() else None,
            }

    if root.exists() and any(root.glob("*.skeleton")):
        parent = root.parent
        scores_csv = parent / "Participants_with_Performance_Scores.csv"
        info_csv = parent / "Participants_Information.csv"
        return {
            "skeleton_root": root,
            "scores_csv": scores_csv if scores_csv.exists() else None,
            "info_csv": info_csv if info_csv.exists() else None,
        }

    return {"skeleton_root": None, "scores_csv": None, "info_csv": None}



def _load_score_lookup(scores_csv: Path | None) -> dict[tuple[str, str], dict[str, float]]:
    lookup: dict[tuple[str, str], dict[str, float]] = {}
    if scores_csv is None or not scores_csv.exists():
        LOGGER.warning("[UI-PRMD] score CSV missing; samples will stay mostly unlabeled")
        return lookup

    with scores_csv.open("r", encoding="utf-8-sig", newline="") as handle:
        reader = csv.DictReader(handle)
        for row in reader:
            participant_id = str(row.get("Partcipant Id", "")).strip()
            exercise_type = _normalize_exercise_type(row.get("Exercise Type"))
            if not participant_id or not exercise_type:
                continue
            performance = _safe_float(row.get("Performance Outcome"))
            control = _safe_float(row.get("Control Factor"))
            lookup[(participant_id, exercise_type)] = {
                "performance_outcome": performance if performance is not None else float("nan"),
                "control_factor": control if control is not None else float("nan"),
            }
    return lookup



def _parse_skeleton_file(
    path: Path,
    score_lookup: dict[tuple[str, str], dict[str, float]],
) -> SequenceSample | None:
    match = re.match(r"^(P\d+)_([A-Za-z]+)_(\d+)_Exercise Type (\d+)$", path.stem)
    if match is None:
        LOGGER.info("[UI-PRMD] skipping file with unexpected name: %s", path)
        return None

    participant_id = match.group(1)
    gender = match.group(2)
    age = match.group(3)
    exercise_type = _normalize_exercise_type(f"Exercise Type {match.group(4)}")
    exercise_name, exercise_family = _EXERCISE_TYPE_MAP.get(
        exercise_type,
        (exercise_type.replace(" ", "_"), exercise_type.replace(" ", "_")),
    )

    try:
        normalized_keypoints, raw_keypoints, confidence_values, frame_count = _read_skeleton_sequence(path)
    except Exception as exc:
        LOGGER.warning("[UI-PRMD] failed to parse %s: %s", path, exc)
        return None

    score_entry = score_lookup.get((participant_id, exercise_type), {})
    primary_label = _map_score_to_label(
        score_entry.get("performance_outcome"),
        score_entry.get("control_factor"),
    )
    notes = (
        "Bootstrap UI-PRMD sequence from local Kinect skeleton export. "
        f"Raw exercise type: {exercise_type}. Participant gender={gender}, age={age}."
    )
    if exercise_family.startswith("unsupported_ui_prmd_type_"):
        notes += " This exercise type does not overlap cleanly with the current PhysioMe v1 exercise families."
    if primary_label is None:
        notes += " Direct OK/STRUGGLE/UNSAFE label left unlabeled because the public score signal was not strong enough."

    metadata = DatasetSourceMetadata(
        source_dataset="UI-PRMD",
        subject_id=participant_id,
        session_id=path.stem,
        exercise_name=exercise_name,
        exercise_family=exercise_family,
        camera_view="front",
        notes=notes,
    )
    timestamp_start = 0.0
    fps = 30.0
    timestamp_end = max(frame_count - 1, 0) / fps
    tracking_quality = float(np.mean(np.asarray(confidence_values, dtype=np.float32))) if confidence_values else None
    derived_features = None
    if score_entry:
        derived_features = {
            "ui_prmd_performance_outcome": score_entry.get("performance_outcome"),
            "ui_prmd_control_factor": score_entry.get("control_factor"),
        }

    return SequenceSample(
        sample_id=build_sample_id(metadata, timestamp_start),
        metadata=metadata,
        timestamp_start=timestamp_start,
        timestamp_end=timestamp_end,
        fps=fps,
        normalized_keypoints=normalized_keypoints,
        raw_keypoints=raw_keypoints,
        confidence_values=confidence_values,
        derived_features=derived_features,
        primary_label=primary_label,
        secondary_tags=[],
        tracking_quality_score=tracking_quality,
        notes=notes,
        joint_names=list(CANONICAL_JOINT_ORDER),
    )



def _read_skeleton_sequence(path: Path) -> tuple[list[list[list[float]]], list[dict[str, Any]], list[list[float]], int]:
    with path.open("r", encoding="utf-8") as handle:
        lines = [line.strip() for line in handle if line.strip()]
    if not lines:
        raise ValueError("empty skeleton file")

    frame_total = int(lines[0])
    index = 1
    normalized_frames: list[list[list[float]]] = []
    raw_frames: list[dict[str, Any]] = []
    confidence_values: list[list[float]] = []

    for _ in range(frame_total):
        if index >= len(lines):
            break
        body_count = int(lines[index])
        index += 1
        if body_count <= 0:
            normalized_frames.append(_empty_canonical_frame())
            confidence_values.append([0.0] * len(CANONICAL_JOINT_ORDER))
            continue

        best_body: dict[str, Any] | None = None
        best_score = -1.0
        for _body in range(body_count):
            if index >= len(lines):
                break
            _body_metadata = lines[index]
            index += 1
            if index >= len(lines):
                break
            joint_count = int(lines[index])
            index += 1
            joint_rows = lines[index:index + joint_count]
            index += joint_count
            body = _parse_body_joints(joint_rows)
            tracked_score = sum(joint["confidence"] for joint in body.values())
            if tracked_score > best_score:
                best_body = body
                best_score = tracked_score

        if best_body is None:
            normalized_frames.append(_empty_canonical_frame())
            confidence_values.append([0.0] * len(CANONICAL_JOINT_ORDER))
            continue

        canonical_frame, raw_frame = _canonicalize_body(best_body)
        normalized_frame = _normalize_canonical_frame(canonical_frame)
        normalized_frames.append(normalized_frame)
        raw_frames.append({"joints": raw_frame})
        confidence_values.append([joint[2] for joint in normalized_frame])

    return normalized_frames, raw_frames, confidence_values, len(normalized_frames)



def _parse_body_joints(joint_rows: list[str]) -> dict[int, dict[str, float]]:
    body: dict[int, dict[str, float]] = {}
    for joint_index, row in enumerate(joint_rows):
        values = row.split()
        if len(values) < 12:
            continue
        x, y, z = (float(values[0]), float(values[1]), float(values[2]))
        tracking_state = _safe_float(values[-1]) or 0.0
        confidence = min(max(tracking_state / 2.0, 0.0), 1.0)
        body[joint_index] = {
            "x": x,
            "y": y,
            "z": z,
            "confidence": confidence,
            "tracking_state": tracking_state,
        }
    return body



def _canonicalize_body(body: dict[int, dict[str, float]]) -> tuple[list[list[float]], dict[str, Any]]:
    canonical_frame = _empty_canonical_frame()
    raw_frame: dict[str, Any] = {}
    for joint_index, canonical_name in _KINECT_TO_CANONICAL.items():
        if joint_index not in body:
            continue
        payload = body[joint_index]
        canonical_index = CANONICAL_JOINT_ORDER.index(canonical_name)
        canonical_frame[canonical_index] = [payload["x"], payload["y"], payload["confidence"]]
        raw_frame[canonical_name] = payload
    return canonical_frame, raw_frame



def _normalize_canonical_frame(frame: list[list[float]]) -> list[list[float]]:
    values = np.asarray(frame, dtype=np.float32)
    joint_lookup = {name: values[index] for index, name in enumerate(CANONICAL_JOINT_ORDER)}

    center = joint_lookup.get("mid_hip", np.zeros((3,), dtype=np.float32))[:2]
    left_shoulder = joint_lookup.get("left_shoulder", np.zeros((3,), dtype=np.float32))[:2]
    right_shoulder = joint_lookup.get("right_shoulder", np.zeros((3,), dtype=np.float32))[:2]
    shoulder_conf = float(joint_lookup.get("left_shoulder", np.zeros((3,), dtype=np.float32))[2] + joint_lookup.get("right_shoulder", np.zeros((3,), dtype=np.float32))[2])
    if shoulder_conf > 0:
        shoulder_center = (left_shoulder + right_shoulder) / 2.0
    else:
        shoulder_center = joint_lookup.get("neck", np.zeros((3,), dtype=np.float32))[:2]

    torso_length = float(np.linalg.norm(shoulder_center - center))
    if torso_length < 1e-4:
        left_hip = joint_lookup.get("left_hip", np.zeros((3,), dtype=np.float32))[:2]
        right_hip = joint_lookup.get("right_hip", np.zeros((3,), dtype=np.float32))[:2]
        torso_length = float(np.linalg.norm(left_hip - right_hip))
    if torso_length < 1e-4:
        torso_length = 1.0

    normalized = values.copy()
    normalized[:, 0] = (values[:, 0] - center[0]) / torso_length
    normalized[:, 1] = (values[:, 1] - center[1]) / torso_length
    return normalized[:, :3].tolist()



def _empty_canonical_frame() -> list[list[float]]:
    return [[0.0, 0.0, 0.0] for _ in CANONICAL_JOINT_ORDER]



def _normalize_exercise_type(value: Any) -> str:
    text = str(value or "").strip().lower()
    return re.sub(r"\s+", " ", text)



def _map_score_to_label(performance: float | None, control: float | None) -> str | None:
    if performance is None or control is None or np.isnan(performance) or np.isnan(control):
        return None
    # Conservative-but-usable mapping for the local public score sheet.
    if performance >= 85.0 and control >= 70.0:
        return "OK"
    if control <= 30.0:
        return "UNSAFE"
    if performance < 85.0 or control < 55.0:
        return "STRUGGLE"
    return None



def _safe_float(value: Any) -> float | None:
    if value is None or value == "":
        return None
    try:
        return float(value)
    except (TypeError, ValueError):
        return None
