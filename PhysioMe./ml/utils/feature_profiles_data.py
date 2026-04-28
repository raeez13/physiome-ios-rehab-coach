"""Shared feature-profile definitions used by the ML pipeline."""

from __future__ import annotations

from dataclasses import dataclass, field


@dataclass(slots=True)
class FeatureProfile:
    """Controls which joints and derived features are used for an exercise family."""

    required_joints: list[str]
    optional_joints: list[str] = field(default_factory=list)
    use_angles: bool = True
    use_velocity: bool = True
    use_confidence: bool = True
    use_symmetry: bool = True
    custom_metrics: list[str] = field(default_factory=list)


UPPER_BODY = ["left_shoulder", "right_shoulder", "left_elbow", "right_elbow", "left_wrist", "right_wrist"]
LOWER_BODY = ["left_hip", "right_hip", "left_knee", "right_knee", "left_ankle", "right_ankle"]

FEATURE_PROFILES: dict[str, FeatureProfile] = {
    "shoulder_rotation": FeatureProfile(
        required_joints=UPPER_BODY,
        optional_joints=["neck", "mid_hip"],
        custom_metrics=["shoulder_rotation_rom", "smoothness", "symmetry", "hesitation"],
    ),
    "arm_raise": FeatureProfile(
        required_joints=UPPER_BODY,
        optional_joints=["neck", "mid_hip", "left_hip", "right_hip"],
        custom_metrics=["raise_height", "shoulder_hike_proxy", "smoothness", "tempo"],
    ),
    "shoulder_extension": FeatureProfile(
        required_joints=UPPER_BODY,
        optional_joints=["neck", "mid_hip", "left_hip", "right_hip"],
        custom_metrics=["extension_rom", "trunk_compensation", "smoothness"],
    ),
    "deep_squat": FeatureProfile(
        required_joints=LOWER_BODY + ["left_shoulder", "right_shoulder"],
        optional_joints=["mid_hip", "neck"],
        custom_metrics=["squat_depth", "hip_knee_angle_trends", "trunk_lean", "hold_stability", "tempo"],
    ),
    "side_lunge": FeatureProfile(
        required_joints=LOWER_BODY + ["left_shoulder", "right_shoulder"],
        optional_joints=["mid_hip", "neck"],
        custom_metrics=["lateral_depth", "stance_asymmetry", "trunk_lean", "return_to_center_control"],
    ),
    "active_straight_leg_raise": FeatureProfile(
        required_joints=LOWER_BODY,
        optional_joints=["mid_hip", "neck", "left_shoulder", "right_shoulder"],
        custom_metrics=["leg_elevation", "knee_extension_consistency", "pelvic_stability", "lift_lower_smoothness"],
    ),
    "sit_to_stand": FeatureProfile(
        required_joints=LOWER_BODY + ["left_shoulder", "right_shoulder"],
        optional_joints=["mid_hip", "neck"],
        custom_metrics=["transition_smoothness", "trunk_lean", "knee_control", "standing_stability"],
    ),
}

GENERIC_KIMORE_PROFILE = FeatureProfile(
    required_joints=[
        "mid_hip",
        "left_shoulder",
        "right_shoulder",
        "left_hip",
        "right_hip",
        "left_knee",
        "right_knee",
        "left_ankle",
        "right_ankle",
    ],
    optional_joints=["neck", "nose", "left_elbow", "right_elbow", "left_wrist", "right_wrist"],
    custom_metrics=["tempo", "symmetry", "trunk_control", "stability"],
)
