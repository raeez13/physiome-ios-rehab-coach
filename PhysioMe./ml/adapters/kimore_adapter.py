"""Skeleton-only adapter for local KIMORE sequence files."""

from __future__ import annotations

from collections import Counter
import csv
import json
import logging
from pathlib import Path
import re
from typing import Any

import numpy as np

from ..utils.exercise_mapping import normalize_exercise_name
from ..utils.feature_extraction import CANONICAL_JOINT_ORDER
from ..utils.schema import DatasetSourceMetadata, SequenceSample, build_sample_id, sanitize_label

LOGGER = logging.getLogger("ml.adapters.kimore")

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

_FILE_RE = re.compile(
    r"^G(?P<group>\d{3})S(?P<subject>\d{3})E(?P<exercise>\d{3})R(?P<repetition>\d{3})$",
    re.IGNORECASE,
)
_IDENTIFIER_COLUMNS = {
    "file",
    "filename",
    "filepath",
    "path",
    "sequence",
    "sequence_id",
    "recording",
    "recording_id",
    "session",
    "session_id",
    "sample_id",
    "group",
    "group_code",
    "subject",
    "subject_id",
    "exercise",
    "exercise_code",
    "repetition",
    "rep",
    "trial",
    "trial_id",
}


def load_kimore_sequences(
    root: Path,
    selected_exercises: set[str] | None = None,
    verbose: bool = False,
) -> tuple[list[SequenceSample], dict[str, Any]]:
    """Load local KIMORE `.skeleton` files into the shared sequence schema."""

    if verbose:
        LOGGER.setLevel(logging.DEBUG)

    stats: dict[str, Any] = {
        "dataset": "KIMORE",
        "root": str(root),
        "missing_root": False,
        "files_seen": 0,
        "samples_loaded": 0,
        "skipped_files": [],
        "counts_by_exercise": {},
        "counts_by_label": {},
        "metadata_fields_detected": [],
        "sidecar_files_loaded": [],
        "sidecar_files_skipped": [],
    }
    if not root.exists():
        LOGGER.warning("KIMORE root missing: %s", root)
        stats["missing_root"] = True
        return [], stats

    sidecar_lookup, detected_fields, loaded_sidecars, skipped_sidecars = _load_sidecar_metadata(root)
    stats["metadata_fields_detected"] = sorted(detected_fields)
    stats["sidecar_files_loaded"] = loaded_sidecars
    stats["sidecar_files_skipped"] = skipped_sidecars

    samples: list[SequenceSample] = []
    counts = Counter()
    label_counts = Counter()
    skeleton_paths = sorted(path for path in root.rglob("*.skeleton") if path.is_file() and not path.name.startswith("."))
    if not skeleton_paths:
        LOGGER.warning("KIMORE root does not contain any .skeleton files: %s", root)

    for path in skeleton_paths:
        stats["files_seen"] += 1
        sample = _parse_skeleton_file(path, sidecar_lookup)
        if sample is None:
            stats["skipped_files"].append(str(path))
            continue
        if selected_exercises and sample.exercise_family not in selected_exercises:
            continue
        samples.append(sample)
        counts[sample.exercise_family] += 1
        label_counts[sample.primary_label or "UNLABELED"] += 1

    stats["samples_loaded"] = len(samples)
    stats["counts_by_exercise"] = dict(sorted(counts.items()))
    stats["counts_by_label"] = dict(sorted(label_counts.items()))
    for exercise_name, count in sorted(counts.items()):
        LOGGER.info("[KIMORE] found %s samples for %s", count, exercise_name)
    return samples, stats


def _parse_skeleton_file(path: Path, sidecar_lookup: dict[str, dict[str, Any]]) -> SequenceSample | None:
    match = _FILE_RE.match(path.stem)
    if match is None:
        LOGGER.info("[KIMORE] skipping file with unexpected name: %s", path)
        return None

    group_code = match.group("group")
    subject_code = match.group("subject")
    exercise_code = match.group("exercise")
    repetition_code = match.group("repetition")
    subject_id = f"G{group_code}S{subject_code}"
    raw_exercise_name = f"exercise_{exercise_code}"
    exercise_family = normalize_exercise_name(raw_exercise_name)

    sidecar = _lookup_sidecar_entry(sidecar_lookup, path.stem, group_code, subject_code, exercise_code, repetition_code)
    try:
        normalized_keypoints, raw_keypoints, confidence_values, frame_count = _read_skeleton_sequence(path)
    except Exception as exc:
        LOGGER.warning("[KIMORE] failed to parse %s: %s", path, exc)
        return None

    label, label_source = _resolve_primary_label(group_code, sidecar)
    derived_features = {
        "kimore_group_code": group_code,
        "kimore_subject_code": subject_code,
        "kimore_exercise_code": exercise_code,
        "kimore_repetition_code": repetition_code,
        "kimore_label_source": label_source,
    }
    if sidecar:
        derived_features.update(sidecar)

    notes = (
        "KIMORE skeleton-only sequence parsed from a local Kinect-style `.skeleton` file. "
        f"Filename tokens: group=G{group_code}, subject=S{subject_code}, exercise=E{exercise_code}, repetition=R{repetition_code}. "
    )
    if label_source == "filename_group_code":
        notes += (
            "No per-sequence clinical score sidecar was detected for this file, so the supervised label is the raw KIMORE cohort "
            f"token KIMORE_GROUP_{group_code} rather than an inferred OK/STRUGGLE/UNSAFE quality label."
        )
    else:
        notes += f"Primary label provided by sidecar metadata field `{label_source}`."

    metadata = DatasetSourceMetadata(
        source_dataset="KIMORE",
        subject_id=subject_id,
        session_id=path.stem,
        exercise_name=raw_exercise_name,
        exercise_family=exercise_family,
        camera_view=None,
        notes=notes,
    )
    fps = _safe_float(sidecar.get("fps")) if sidecar else None
    if fps is None:
        fps = 30.0
    timestamp_start = 0.0
    timestamp_end = max(frame_count - 1, 0) / fps
    tracking_quality = float(np.mean(np.asarray(confidence_values, dtype=np.float32))) if confidence_values else None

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
        primary_label=label,
        secondary_tags=["kimore", "skeleton_only", f"group_{group_code}"],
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

        best_body: dict[int, dict[str, float]] | None = None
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
        if len(values) < 4:
            continue
        x, y, z = (float(values[0]), float(values[1]), float(values[2]))
        tracking_state = _safe_float(values[3]) or 0.0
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
    shoulder_conf = float(
        joint_lookup.get("left_shoulder", np.zeros((3,), dtype=np.float32))[2]
        + joint_lookup.get("right_shoulder", np.zeros((3,), dtype=np.float32))[2]
    )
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


def _load_sidecar_metadata(root: Path) -> tuple[dict[str, dict[str, Any]], set[str], list[str], list[str]]:
    lookup: dict[str, dict[str, Any]] = {}
    detected_fields: set[str] = set()
    loaded_files: list[str] = []
    skipped_files: list[str] = []
    candidate_files = _candidate_sidecar_files(root)

    for path in candidate_files:
        try:
            if path.suffix.lower() == ".csv":
                rows = _read_csv_sidecar(path)
            else:
                rows = _read_json_sidecar(path)
        except Exception as exc:
            LOGGER.info("[KIMORE] skipping unsupported sidecar %s: %s", path, exc)
            skipped_files.append(str(path))
            continue
        if not rows:
            continue
        loaded_files.append(str(path))
        for row in rows:
            for key in _sidecar_keys(row):
                lookup[key] = row
            detected_fields.update(name for name in row.keys() if name not in _IDENTIFIER_COLUMNS)
    return lookup, detected_fields, loaded_files, skipped_files


def _candidate_sidecar_files(root: Path) -> list[Path]:
    candidates: list[Path] = []
    seen: set[Path] = set()

    if not root.exists() or not root.is_dir():
        return candidates
    for pattern in ("*.csv", "*.json"):
        for path in sorted(root.glob(pattern)):
            if path.is_file() and path not in seen:
                candidates.append(path)
                seen.add(path)
    return candidates


def _read_csv_sidecar(path: Path) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    with path.open("r", encoding="utf-8-sig", newline="") as handle:
        reader = csv.DictReader(handle)
        for row in reader:
            cleaned = _clean_metadata_mapping(row)
            if cleaned:
                rows.append(cleaned)
    return rows


def _read_json_sidecar(path: Path) -> list[dict[str, Any]]:
    payload = json.loads(path.read_text(encoding="utf-8"))
    if isinstance(payload, dict):
        if all(isinstance(value, dict) for value in payload.values()):
            return [_clean_metadata_mapping({"filename": key, **value}) for key, value in payload.items()]
        if "items" in payload and isinstance(payload["items"], list):
            return [_clean_metadata_mapping(item) for item in payload["items"] if isinstance(item, dict)]
        return [_clean_metadata_mapping(payload)]
    if isinstance(payload, list):
        return [_clean_metadata_mapping(item) for item in payload if isinstance(item, dict)]
    return []


def _clean_metadata_mapping(row: dict[str, Any]) -> dict[str, Any]:
    cleaned: dict[str, Any] = {}
    for key, value in row.items():
        if value is None or value == "":
            continue
        token = str(key).strip().lower().replace(" ", "_")
        cleaned[token] = value
    return cleaned


def _sidecar_keys(row: dict[str, Any]) -> list[str]:
    keys: list[str] = []
    for field in ("filename", "file", "path", "sequence_id", "session_id", "recording_id", "sample_id"):
        value = row.get(field)
        if value:
            keys.append(Path(str(value)).stem.upper())

    group_code = _coerce_three_digit(row.get("group_code") or row.get("group"))
    subject_code = _coerce_three_digit(row.get("subject_id") or row.get("subject"))
    exercise_code = _coerce_three_digit(row.get("exercise_code") or row.get("exercise"))
    repetition_code = _coerce_three_digit(row.get("repetition") or row.get("rep") or row.get("trial"))
    if group_code and subject_code and exercise_code and repetition_code:
        keys.append(f"G{group_code}S{subject_code}E{exercise_code}R{repetition_code}")
    return list(dict.fromkeys(keys))


def _lookup_sidecar_entry(
    lookup: dict[str, dict[str, Any]],
    stem: str,
    group_code: str,
    subject_code: str,
    exercise_code: str,
    repetition_code: str,
) -> dict[str, Any]:
    for key in (
        stem.upper(),
        f"G{group_code}S{subject_code}E{exercise_code}R{repetition_code}",
    ):
        if key in lookup:
            return dict(lookup[key])
    return {}


def _resolve_primary_label(group_code: str, sidecar: dict[str, Any]) -> tuple[str, str]:
    for field in ("primary_label", "label", "quality_label", "clinical_label", "target"):
        label = sanitize_label(sidecar.get(field))
        if label:
            return label, field
    return f"KIMORE_GROUP_{group_code}", "filename_group_code"


def _coerce_three_digit(value: Any) -> str | None:
    if value is None or value == "":
        return None
    digits = re.sub(r"\D+", "", str(value))
    if not digits:
        return None
    return digits.zfill(3)


def _safe_float(value: Any) -> float | None:
    if value is None or value == "":
        return None
    try:
        return float(value)
    except (TypeError, ValueError):
        return None
