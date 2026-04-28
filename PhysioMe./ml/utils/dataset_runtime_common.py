"""Shared dataset CLI constants and helpers for the ML pipeline."""

from __future__ import annotations

from ..utils.exercise_mapping import normalize_exercise_name

KIMORE_EXERCISES = [f"kimore_exercise_{index:03d}" for index in range(2, 10)]

EXERCISE_PRESETS = {
    "upper_body_only": {"shoulder_rotation", "arm_raise", "shoulder_extension"},
    "lower_body_only": {"deep_squat", "side_lunge", "active_straight_leg_raise"},
    "all_v1_exercises": {
        "shoulder_rotation",
        "arm_raise",
        "shoulder_extension",
        "deep_squat",
        "side_lunge",
        "active_straight_leg_raise",
    },
    "kimore_all": set(KIMORE_EXERCISES),
}

INSPECT_DATASET_CHOICES = ["all", "ui_prmd", "physiome", "kimore"]
PREPARE_MODE_CHOICES = ["ui_prmd_only", "physiome_only", "combined", "kimore_only", "combined_with_kimore"]


def selected_exercises(profile_name: str | None, raw_exercises: list[str]) -> set[str] | None:
    selected = set(EXERCISE_PRESETS.get(profile_name, set()))
    selected.update(normalize_exercise_name(item) for item in raw_exercises if item)
    return selected or None
