"""Reusable temporal feature extraction for pose-based rehab movement sequences."""

from __future__ import annotations

from collections import defaultdict
import logging
import math
from typing import Any

import numpy as np

from .feature_config import FeatureProfile
from .schema import SequenceSample

LOGGER = logging.getLogger("ml.features")

CANONICAL_JOINT_ORDER = [
    "nose",
    "neck",
    "mid_hip",
    "left_shoulder",
    "right_shoulder",
    "left_elbow",
    "right_elbow",
    "left_wrist",
    "right_wrist",
    "left_hip",
    "right_hip",
    "left_knee",
    "right_knee",
    "left_ankle",
    "right_ankle",
]

JOINT_ALIASES = {
    "root": "mid_hip",
    "pelvis": "mid_hip",
    "hip_center": "mid_hip",
    "midhip": "mid_hip",
    "leftshoulder": "left_shoulder",
    "rightshoulder": "right_shoulder",
    "leftelbow": "left_elbow",
    "rightelbow": "right_elbow",
    "leftwrist": "left_wrist",
    "rightwrist": "right_wrist",
    "lefthip": "left_hip",
    "righthip": "right_hip",
    "leftknee": "left_knee",
    "rightknee": "right_knee",
    "leftankle": "left_ankle",
    "rightankle": "right_ankle",
    "lefthand": "left_wrist",
    "righthand": "right_wrist",
    "leftfoot": "left_ankle",
    "rightfoot": "right_ankle",
    "spinebase": "mid_hip",
    "spineshoulder": "neck",
    "head": "nose",
}

LEFT_RIGHT_PAIRS = [
    ("left_shoulder", "right_shoulder"),
    ("left_elbow", "right_elbow"),
    ("left_wrist", "right_wrist"),
    ("left_hip", "right_hip"),
    ("left_knee", "right_knee"),
    ("left_ankle", "right_ankle"),
]

ANGLE_TRIPLETS = {
    "left_elbow_angle": ("left_shoulder", "left_elbow", "left_wrist"),
    "right_elbow_angle": ("right_shoulder", "right_elbow", "right_wrist"),
    "left_knee_angle": ("left_hip", "left_knee", "left_ankle"),
    "right_knee_angle": ("right_hip", "right_knee", "right_ankle"),
    "left_hip_angle": ("left_shoulder", "left_hip", "left_knee"),
    "right_hip_angle": ("right_shoulder", "right_hip", "right_knee"),
}


class FeatureExtractionError(RuntimeError):
    """Raised when a sample does not contain enough signal for feature extraction."""



def normalize_joint_name(name: str) -> str:
    """Map raw joint names into the shared canonical joint vocabulary."""

    token = "".join(ch for ch in name.strip().lower() if ch.isalnum() or ch == "_")
    token = token.replace("__", "_")
    return JOINT_ALIASES.get(token, token)



def align_to_canonical(sample: SequenceSample) -> tuple[np.ndarray, list[str]]:
    """Return the sequence aligned to the canonical joint order as [T, J, 3]."""

    if not sample.normalized_keypoints:
        return np.zeros((0, len(CANONICAL_JOINT_ORDER), 3), dtype=np.float32), list(CANONICAL_JOINT_ORDER)

    joint_names = [normalize_joint_name(name) for name in sample.joint_names]
    if not joint_names:
        frame_joint_count = len(sample.normalized_keypoints[0]) if sample.normalized_keypoints else 0
        joint_names = CANONICAL_JOINT_ORDER[:frame_joint_count]

    joint_index = {name: idx for idx, name in enumerate(joint_names)}
    source = np.asarray(sample.normalized_keypoints, dtype=np.float32)
    if source.ndim != 3:
        raise FeatureExtractionError(f"sample {sample.sample_id} has malformed keypoint tensor")
    if source.shape[-1] == 2:
        confidence = np.zeros((source.shape[0], source.shape[1], 1), dtype=np.float32)
        source = np.concatenate([source, confidence], axis=-1)
    if source.shape[-1] < 3:
        raise FeatureExtractionError(f"sample {sample.sample_id} keypoints must expose at least x/y/confidence")

    aligned = np.zeros((source.shape[0], len(CANONICAL_JOINT_ORDER), 3), dtype=np.float32)
    for canonical_index, joint_name in enumerate(CANONICAL_JOINT_ORDER):
        source_index = joint_index.get(joint_name)
        if source_index is None or source_index >= source.shape[1]:
            continue
        aligned[:, canonical_index, :] = source[:, source_index, :3]
    return aligned, list(CANONICAL_JOINT_ORDER)



def extract_feature_bundle(sample: SequenceSample, profile: FeatureProfile) -> dict[str, Any]:
    """Extract padded temporal features and summary statistics for one sample."""

    # Keep feature creation deterministic: Core ML export records this exact feature
    # ordering, so a future iOS runtime must reproduce it rather than invent a new order.
    aligned, canonical_order = align_to_canonical(sample)
    if aligned.shape[0] < 2:
        raise FeatureExtractionError(f"sample {sample.sample_id} does not contain enough frames")

    selected_joints = [joint for joint in profile.required_joints + profile.optional_joints if joint in canonical_order]
    if not selected_joints:
        raise FeatureExtractionError(f"sample {sample.sample_id} has no usable joints for {sample.exercise_family}")

    joint_indices = [canonical_order.index(joint) for joint in selected_joints]
    selected = aligned[:, joint_indices, :]
    coords = selected[..., :2]
    confidence = selected[..., 2]
    velocities = _first_difference(coords)
    jerk = _second_difference(coords)

    frame_features: list[np.ndarray] = []
    feature_names: list[str] = []

    for local_index, joint_name in enumerate(selected_joints):
        frame_features.append(coords[:, local_index, 0:1])
        frame_features.append(coords[:, local_index, 1:2])
        feature_names.extend([f"{joint_name}_x", f"{joint_name}_y"])
        if profile.use_confidence:
            frame_features.append(confidence[:, local_index:local_index + 1])
            feature_names.append(f"{joint_name}_confidence")
        if profile.use_velocity:
            frame_features.append(velocities[:, local_index, 0:1])
            frame_features.append(velocities[:, local_index, 1:2])
            feature_names.extend([f"{joint_name}_vx", f"{joint_name}_vy"])

    if profile.use_angles:
        for angle_name, (joint_a, joint_b, joint_c) in ANGLE_TRIPLETS.items():
            if joint_a in canonical_order and joint_b in canonical_order and joint_c in canonical_order:
                angles = _joint_angle_series(
                    aligned[:, canonical_order.index(joint_a), :2],
                    aligned[:, canonical_order.index(joint_b), :2],
                    aligned[:, canonical_order.index(joint_c), :2],
                )
                frame_features.append(angles[:, None])
                feature_names.append(angle_name)
                if profile.use_velocity:
                    angle_velocity = _first_difference_scalar(angles)
                    frame_features.append(angle_velocity[:, None])
                    feature_names.append(f"{angle_name}_velocity")

    if profile.use_symmetry:
        for left_joint, right_joint in LEFT_RIGHT_PAIRS:
            if left_joint in canonical_order and right_joint in canonical_order:
                left_idx = canonical_order.index(left_joint)
                right_idx = canonical_order.index(right_joint)
                delta = np.abs(aligned[:, left_idx, :2] - aligned[:, right_idx, :2])
                frame_features.append(delta[:, 0:1])
                frame_features.append(delta[:, 1:2])
                feature_names.extend([f"{left_joint}_{right_joint}_dx", f"{left_joint}_{right_joint}_dy"])

    custom_sequences = _exercise_specific_sequences(aligned, canonical_order, sample.exercise_family)
    for name, values in custom_sequences.items():
        frame_features.append(values[:, None])
        feature_names.append(name)

    feature_matrix = np.concatenate(frame_features, axis=1).astype(np.float32)
    summary_features = _summary_statistics(feature_matrix, feature_names)
    summary_features.update(_exercise_specific_summary(custom_sequences))
    summary_features["duration_seconds"] = float(_sequence_duration_seconds(sample, aligned.shape[0]))
    summary_features["frame_count"] = float(aligned.shape[0])
    summary_features["tracking_quality_score"] = float(sample.tracking_quality_score or np.mean(confidence))
    summary_features["required_joints_min_confidence"] = float(_required_joints_min_confidence(aligned, canonical_order, profile.required_joints))
    summary_features["required_joint_missing_ratio"] = float(_required_joint_missing_ratio(aligned, canonical_order, profile.required_joints))
    summary_features["smoothness_jerk_proxy"] = float(np.mean(np.linalg.norm(jerk.reshape(jerk.shape[0], -1), axis=1)))
    summary_features["stability_hold_variance"] = float(np.var(coords.reshape(coords.shape[0], -1)))

    return {
        "feature_matrix": feature_matrix,
        "feature_names": feature_names,
        "summary_features": summary_features,
        "tracking_quality_score": float(sample.tracking_quality_score or np.mean(confidence)),
        "missing_ratio": float(_required_joint_missing_ratio(aligned, canonical_order, profile.required_joints)),
        "canonical_joints": selected_joints,
    }



def _first_difference(values: np.ndarray) -> np.ndarray:
    if values.shape[0] <= 1:
        return np.zeros_like(values)
    diff = np.diff(values, axis=0, prepend=values[[0]])
    return diff.astype(np.float32)



def _second_difference(values: np.ndarray) -> np.ndarray:
    return _first_difference(_first_difference(values))



def _first_difference_scalar(values: np.ndarray) -> np.ndarray:
    if values.shape[0] <= 1:
        return np.zeros_like(values)
    return np.diff(values, prepend=values[[0]]).astype(np.float32)



def _joint_angle_series(a: np.ndarray, b: np.ndarray, c: np.ndarray) -> np.ndarray:
    ba = a - b
    bc = c - b
    ba_norm = np.linalg.norm(ba, axis=1)
    bc_norm = np.linalg.norm(bc, axis=1)
    denom = np.clip(ba_norm * bc_norm, 1e-6, None)
    cosine = np.sum(ba * bc, axis=1) / denom
    cosine = np.clip(cosine, -1.0, 1.0)
    return np.degrees(np.arccos(cosine)).astype(np.float32)



def _summary_statistics(feature_matrix: np.ndarray, feature_names: list[str]) -> dict[str, float]:
    summary: dict[str, float] = {}
    means = np.mean(feature_matrix, axis=0)
    stds = np.std(feature_matrix, axis=0)
    minimums = np.min(feature_matrix, axis=0)
    maximums = np.max(feature_matrix, axis=0)
    for index, name in enumerate(feature_names):
        summary[f"{name}_mean"] = float(means[index])
        summary[f"{name}_std"] = float(stds[index])
        summary[f"{name}_min"] = float(minimums[index])
        summary[f"{name}_max"] = float(maximums[index])
        summary[f"{name}_rom"] = float(maximums[index] - minimums[index])
    return summary



def _exercise_specific_sequences(aligned: np.ndarray, joint_names: list[str], exercise_family: str) -> dict[str, np.ndarray]:
    metrics: dict[str, np.ndarray] = {}
    joint_lookup = {name: joint_names.index(name) for name in joint_names}

    def point(name: str) -> np.ndarray:
        return aligned[:, joint_lookup[name], :2]

    if exercise_family in {"arm_raise", "shoulder_rotation", "shoulder_extension"}:
        if "left_wrist" in joint_lookup and "right_wrist" in joint_lookup and "mid_hip" in joint_lookup:
            wrist_height = -(point("left_wrist")[:, 1] + point("right_wrist")[:, 1]) / 2.0
            metrics["upper_limb_rom_proxy"] = wrist_height.astype(np.float32)
        if "left_shoulder" in joint_lookup and "right_shoulder" in joint_lookup and "mid_hip" in joint_lookup:
            shoulder_mid = (point("left_shoulder") + point("right_shoulder")) / 2.0
            metrics["trunk_compensation_proxy"] = np.linalg.norm(shoulder_mid - point("mid_hip"), axis=1).astype(np.float32)
        if "left_wrist" in joint_lookup and "right_wrist" in joint_lookup:
            metrics["upper_asymmetry_proxy"] = np.abs(point("left_wrist")[:, 1] - point("right_wrist")[:, 1]).astype(np.float32)
    if exercise_family == "deep_squat":
        if "left_hip" in joint_lookup and "right_hip" in joint_lookup and "left_knee" in joint_lookup and "right_knee" in joint_lookup:
            hip_y = (point("left_hip")[:, 1] + point("right_hip")[:, 1]) / 2.0
            knee_y = (point("left_knee")[:, 1] + point("right_knee")[:, 1]) / 2.0
            metrics["squat_depth_proxy"] = (knee_y - hip_y).astype(np.float32)
        if "left_shoulder" in joint_lookup and "right_shoulder" in joint_lookup and "mid_hip" in joint_lookup:
            shoulders_mid = (point("left_shoulder") + point("right_shoulder")) / 2.0
            metrics["trunk_lean_proxy"] = (shoulders_mid[:, 0] - point("mid_hip")[:, 0]).astype(np.float32)
    if exercise_family == "side_lunge":
        if "mid_hip" in joint_lookup and "left_ankle" in joint_lookup and "right_ankle" in joint_lookup:
            center = point("mid_hip")[:, 0]
            base = (point("left_ankle")[:, 0] + point("right_ankle")[:, 0]) / 2.0
            metrics["lateral_displacement_proxy"] = np.abs(center - base).astype(np.float32)
        if "left_knee" in joint_lookup and "right_knee" in joint_lookup:
            metrics["weight_shift_asymmetry_proxy"] = np.abs(point("left_knee")[:, 0] - point("right_knee")[:, 0]).astype(np.float32)
    if exercise_family == "active_straight_leg_raise":
        if "left_ankle" in joint_lookup and "right_ankle" in joint_lookup and "mid_hip" in joint_lookup:
            ankles_y = np.minimum(point("left_ankle")[:, 1], point("right_ankle")[:, 1])
            metrics["leg_elevation_proxy"] = (point("mid_hip")[:, 1] - ankles_y).astype(np.float32)
        if "left_knee" in joint_lookup and "left_ankle" in joint_lookup and "right_knee" in joint_lookup and "right_ankle" in joint_lookup:
            metrics["knee_extension_consistency_proxy"] = np.abs(point("left_knee")[:, 1] - point("left_ankle")[:, 1]).astype(np.float32)
    if exercise_family == "sit_to_stand":
        if "left_hip" in joint_lookup and "right_hip" in joint_lookup and "left_ankle" in joint_lookup and "right_ankle" in joint_lookup:
            hip_height = -(point("left_hip")[:, 1] + point("right_hip")[:, 1]) / 2.0
            ankle_height = -(point("left_ankle")[:, 1] + point("right_ankle")[:, 1]) / 2.0
            metrics["sit_to_stand_transition_proxy"] = (hip_height - ankle_height).astype(np.float32)
    return metrics



def _exercise_specific_summary(custom_sequences: dict[str, np.ndarray]) -> dict[str, float]:
    summary: dict[str, float] = {}
    for name, values in custom_sequences.items():
        if values.size == 0:
            continue
        summary[f"{name}_mean"] = float(np.mean(values))
        summary[f"{name}_std"] = float(np.std(values))
        summary[f"{name}_rom"] = float(np.max(values) - np.min(values))
    return summary



def _sequence_duration_seconds(sample: SequenceSample, frame_count: int) -> float:
    if sample.timestamp_start is not None and sample.timestamp_end is not None:
        return float(max(0.0, sample.timestamp_end - sample.timestamp_start))
    if sample.fps and sample.fps > 0:
        return float(frame_count / sample.fps)
    return float(frame_count)



def _required_joints_min_confidence(aligned: np.ndarray, joint_names: list[str], required_joints: list[str]) -> float:
    indices = [joint_names.index(name) for name in required_joints if name in joint_names]
    if not indices:
        return 0.0
    return float(np.min(aligned[:, indices, 2]))



def _required_joint_missing_ratio(aligned: np.ndarray, joint_names: list[str], required_joints: list[str]) -> float:
    indices = [joint_names.index(name) for name in required_joints if name in joint_names]
    if not indices:
        return 1.0
    confidence = aligned[:, indices, 2]
    return float(np.mean(confidence < 0.2))
