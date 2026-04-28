"""Unified schema models for UI-PRMD bootstrap data and PhysioMe local windows."""

from __future__ import annotations

from dataclasses import asdict, dataclass, field
import json
from pathlib import Path
from typing import Any

LABEL_ORDER = ["OK", "STRUGGLE", "UNSAFE"]


@dataclass(slots=True)
class DatasetSourceMetadata:
    """Dataset-level provenance for a sample."""

    source_dataset: str
    subject_id: str
    session_id: str
    exercise_name: str
    exercise_family: str
    camera_view: str | None = None
    notes: str | None = None


@dataclass(slots=True)
class WindowSample:
    """A single pose window in the canonical PhysioMe schema."""

    sample_id: str
    source_dataset: str
    subject_id: str
    session_id: str
    exercise_name: str
    exercise_family: str
    camera_view: str | None
    timestamp_start: float | None
    timestamp_end: float | None
    fps: float | None
    normalized_keypoints: list[list[list[float]]]
    raw_keypoints: list[dict[str, Any]] | None = None
    confidence_values: list[list[float]] | None = None
    derived_features: dict[str, Any] | None = None
    primary_label: str | None = None
    secondary_tags: list[str] = field(default_factory=list)
    tracking_quality_score: float | None = None
    notes: str | None = None
    joint_names: list[str] = field(default_factory=list)

    def to_dict(self) -> dict[str, Any]:
        payload = asdict(self)
        payload["primary_label"] = sanitize_label(self.primary_label)
        payload["secondary_tags"] = normalize_secondary_tags(self.secondary_tags)
        return payload

    @classmethod
    def from_dict(cls, payload: dict[str, Any]) -> "WindowSample":
        return cls(
            sample_id=str(payload.get("sample_id", "unknown_window")),
            source_dataset=str(payload.get("source_dataset", "unknown")),
            subject_id=str(payload.get("subject_id", "unknown_subject")),
            session_id=str(payload.get("session_id", "unknown_session")),
            exercise_name=str(payload.get("exercise_name", "unknown_exercise")),
            exercise_family=str(payload.get("exercise_family", "unknown_exercise")),
            camera_view=payload.get("camera_view"),
            timestamp_start=_optional_float(payload.get("timestamp_start")),
            timestamp_end=_optional_float(payload.get("timestamp_end")),
            fps=_optional_float(payload.get("fps")),
            normalized_keypoints=_coerce_keypoints(payload.get("normalized_keypoints")),
            raw_keypoints=payload.get("raw_keypoints"),
            confidence_values=_coerce_confidence(payload.get("confidence_values")),
            derived_features=_coerce_dict(payload.get("derived_features")),
            primary_label=sanitize_label(payload.get("primary_label")),
            secondary_tags=normalize_secondary_tags(payload.get("secondary_tags", [])),
            tracking_quality_score=_optional_float(payload.get("tracking_quality_score")),
            notes=_optional_str(payload.get("notes")),
            joint_names=[str(name) for name in payload.get("joint_names", [])],
        )


@dataclass(slots=True)
class SequenceSample:
    """A movement sequence used for training, fine-tuning, or inspection."""

    sample_id: str
    metadata: DatasetSourceMetadata
    timestamp_start: float | None
    timestamp_end: float | None
    fps: float | None
    normalized_keypoints: list[list[list[float]]]
    raw_keypoints: list[dict[str, Any]] | None = None
    confidence_values: list[list[float]] | None = None
    derived_features: dict[str, Any] | None = None
    primary_label: str | None = None
    secondary_tags: list[str] = field(default_factory=list)
    tracking_quality_score: float | None = None
    notes: str | None = None
    joint_names: list[str] = field(default_factory=list)
    windows: list[WindowSample] = field(default_factory=list)

    @property
    def source_dataset(self) -> str:
        return self.metadata.source_dataset

    @property
    def subject_id(self) -> str:
        return self.metadata.subject_id

    @property
    def session_id(self) -> str:
        return self.metadata.session_id

    @property
    def exercise_name(self) -> str:
        return self.metadata.exercise_name

    @property
    def exercise_family(self) -> str:
        return self.metadata.exercise_family

    @property
    def camera_view(self) -> str | None:
        return self.metadata.camera_view

    @property
    def frame_count(self) -> int:
        return len(self.normalized_keypoints)

    def to_dict(self) -> dict[str, Any]:
        return {
            "sample_id": self.sample_id,
            "source_dataset": self.metadata.source_dataset,
            "subject_id": self.metadata.subject_id,
            "session_id": self.metadata.session_id,
            "exercise_name": self.metadata.exercise_name,
            "exercise_family": self.metadata.exercise_family,
            "camera_view": self.metadata.camera_view,
            "timestamp_start": self.timestamp_start,
            "timestamp_end": self.timestamp_end,
            "fps": self.fps,
            "normalized_keypoints": self.normalized_keypoints,
            "raw_keypoints": self.raw_keypoints,
            "confidence_values": self.confidence_values,
            "derived_features": self.derived_features,
            "primary_label": sanitize_label(self.primary_label),
            "secondary_tags": normalize_secondary_tags(self.secondary_tags),
            "tracking_quality_score": self.tracking_quality_score,
            "notes": self.notes or self.metadata.notes,
            "joint_names": self.joint_names,
            "windows": [window.to_dict() for window in self.windows],
        }

    @classmethod
    def from_dict(cls, payload: dict[str, Any]) -> "SequenceSample":
        metadata = DatasetSourceMetadata(
            source_dataset=str(payload.get("source_dataset", "unknown")),
            subject_id=str(payload.get("subject_id", "unknown_subject")),
            session_id=str(payload.get("session_id", "unknown_session")),
            exercise_name=str(payload.get("exercise_name", "unknown_exercise")),
            exercise_family=str(payload.get("exercise_family", "unknown_exercise")),
            camera_view=payload.get("camera_view"),
            notes=_optional_str(payload.get("notes")),
        )
        return cls(
            sample_id=str(payload.get("sample_id", build_sample_id(metadata, payload.get("timestamp_start")))),
            metadata=metadata,
            timestamp_start=_optional_float(payload.get("timestamp_start")),
            timestamp_end=_optional_float(payload.get("timestamp_end")),
            fps=_optional_float(payload.get("fps")),
            normalized_keypoints=_coerce_keypoints(payload.get("normalized_keypoints")),
            raw_keypoints=payload.get("raw_keypoints"),
            confidence_values=_coerce_confidence(payload.get("confidence_values")),
            derived_features=_coerce_dict(payload.get("derived_features")),
            primary_label=sanitize_label(payload.get("primary_label")),
            secondary_tags=normalize_secondary_tags(payload.get("secondary_tags", [])),
            tracking_quality_score=_optional_float(payload.get("tracking_quality_score")),
            notes=_optional_str(payload.get("notes")),
            joint_names=[str(name) for name in payload.get("joint_names", [])],
            windows=[WindowSample.from_dict(item) for item in payload.get("windows", [])],
        )


def sanitize_label(value: Any) -> str | None:
    if value is None:
        return None
    candidate = str(value).strip().upper()
    return candidate if candidate in LABEL_ORDER else None


def normalize_secondary_tags(tags: list[str] | tuple[str, ...] | set[str] | None) -> list[str]:
    if not tags:
        return []
    cleaned: list[str] = []
    for tag in tags:
        token = str(tag).strip().lower().replace(" ", "_").replace("-", "_")
        if token:
            cleaned.append(token)
    return sorted(dict.fromkeys(cleaned))


def build_sample_id(metadata: DatasetSourceMetadata, timestamp_start: float | None) -> str:
    timestamp_token = "na" if timestamp_start is None else str(round(float(timestamp_start), 3)).replace(".", "_")
    return "__".join(
        [
            metadata.source_dataset.lower().replace(" ", "_"),
            metadata.subject_id or "unknown_subject",
            metadata.session_id or "unknown_session",
            metadata.exercise_family or "unknown_exercise",
            timestamp_token,
        ]
    )


def write_sequence_jsonl(samples: list[SequenceSample], path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8") as handle:
        for sample in samples:
            handle.write(json.dumps(sample.to_dict(), ensure_ascii=True))
            handle.write("\n")


def read_sequence_jsonl(path: Path) -> list[SequenceSample]:
    if not path.exists():
        return []
    samples: list[SequenceSample] = []
    with path.open("r", encoding="utf-8") as handle:
        for line in handle:
            line = line.strip()
            if not line:
                continue
            samples.append(SequenceSample.from_dict(json.loads(line)))
    return samples


def _optional_float(value: Any) -> float | None:
    if value is None or value == "":
        return None
    try:
        return float(value)
    except (TypeError, ValueError):
        return None


def _optional_str(value: Any) -> str | None:
    if value is None:
        return None
    text = str(value).strip()
    return text or None


def _coerce_dict(value: Any) -> dict[str, Any] | None:
    return value if isinstance(value, dict) else None


def _coerce_keypoints(value: Any) -> list[list[list[float]]]:
    if not isinstance(value, list):
        return []
    frames: list[list[list[float]]] = []
    for frame in value:
        if not isinstance(frame, list):
            continue
        joints: list[list[float]] = []
        for joint in frame:
            if not isinstance(joint, list):
                continue
            joints.append([float(component) for component in joint])
        frames.append(joints)
    return frames


def _coerce_confidence(value: Any) -> list[list[float]] | None:
    if not isinstance(value, list):
        return None
    rows: list[list[float]] = []
    for row in value:
        if not isinstance(row, list):
            continue
        rows.append([float(component) for component in row])
    return rows
