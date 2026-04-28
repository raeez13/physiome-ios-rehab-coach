"""Exercise-name normalization for the PhysioMe v1 pipeline."""

from __future__ import annotations

import logging
import re

LOGGER = logging.getLogger("ml.exercise_mapping")

SUPPORTED_EXERCISES = [
    "shoulder_rotation",
    "arm_raise",
    "shoulder_extension",
    "deep_squat",
    "side_lunge",
    "active_straight_leg_raise",
    "sit_to_stand",
    "kimore_lateral_trunk_tilt",
    "kimore_trunk_rotation",
    "kimore_pelvis_rotation",
]

_RAW_PATTERNS: list[tuple[re.Pattern[str], str]] = [
    (re.compile(r"standing\s+shoulder\s+internal\s+external\s+rotation"), "shoulder_rotation"),
    (re.compile(r"shoulder\s+internal\s+external\s+rotation"), "shoulder_rotation"),
    (re.compile(r"shoulder\s+rotation"), "shoulder_rotation"),
    (re.compile(r"standing\s+shoulder\s+abduction"), "arm_raise"),
    (re.compile(r"standing\s+shoulder\s+scaption"), "arm_raise"),
    (re.compile(r"arm\s+raise"), "arm_raise"),
    (re.compile(r"lifting\s+the\s+arms"), "arm_raise"),
    (re.compile(r"lift(ing)?\s+arms"), "arm_raise"),
    (re.compile(r"shoulder\s+extension"), "shoulder_extension"),
    (re.compile(r"deep\s+squat"), "deep_squat"),
    (re.compile(r"squatting"), "deep_squat"),
    (re.compile(r"side\s+lunge"), "side_lunge"),
    (re.compile(r"standing\s+active\s+straight\s+leg\s+raise"), "active_straight_leg_raise"),
    (re.compile(r"active\s+straight\s+leg\s+raise"), "active_straight_leg_raise"),
    (re.compile(r"sit\s+to\s+stand"), "sit_to_stand"),
    (re.compile(r"lateral\s+tilt\s+of\s+trunk"), "kimore_lateral_trunk_tilt"),
    (re.compile(r"lateral\s+trunk\s+tilt"), "kimore_lateral_trunk_tilt"),
    (re.compile(r"trunk\s+rotation"), "kimore_trunk_rotation"),
    (re.compile(r"pelvis\s+rotation"), "kimore_pelvis_rotation"),
    (re.compile(r"pelvic\s+rotation"), "kimore_pelvis_rotation"),
]

_WARNED_UNRESOLVED_KIMORE: set[str] = set()


def normalize_exercise_name(raw_name: str) -> str:
    """Map raw dataset exercise names to the PhysioMe v1 canonical names."""

    normalized = _normalize_tokens(raw_name)
    if not normalized:
        return "unknown_exercise"

    kimore_name = _normalize_kimore_exercise_code(normalized)
    if kimore_name is not None:
        return kimore_name

    for pattern, canonical in _RAW_PATTERNS:
        if pattern.search(normalized):
            return canonical

    token_set = set(normalized.split())
    if {"shoulder", "rotation"}.issubset(token_set):
        return "shoulder_rotation"
    if "abduction" in token_set or "scaption" in token_set or {"arm", "raise"}.issubset(token_set):
        return "arm_raise"
    if {"shoulder", "extension"}.issubset(token_set):
        return "shoulder_extension"
    if {"deep", "squat"}.issubset(token_set) or "squat" in token_set:
        return "deep_squat"
    if {"side", "lunge"}.issubset(token_set) or "lunge" in token_set:
        return "side_lunge"
    if {"straight", "leg", "raise"}.issubset(token_set):
        return "active_straight_leg_raise"
    if {"sit", "stand"}.issubset(token_set):
        return "sit_to_stand"

    fallback = normalized.replace(" ", "_")
    if fallback.startswith("kimore_"):
        _warn_once_for_unmapped_kimore(fallback)
    return fallback


def get_exercise_family(name: str) -> str:
    """Return the canonical exercise family for a normalized or raw name."""

    return normalize_exercise_name(name)


def list_supported_exercises() -> list[str]:
    """Return the canonical v1 exercise list."""

    return list(SUPPORTED_EXERCISES)


def _normalize_tokens(raw_name: str) -> str:
    cleaned = re.sub(r"[^a-z0-9]+", " ", (raw_name or "").strip().lower())
    return re.sub(r"\s+", " ", cleaned).strip()


def _normalize_kimore_exercise_code(normalized: str) -> str | None:
    for pattern in (
        r"^(?:kimore\s+)?exercise\s+(\d+)$",
        r"^(?:kimore\s+)?ex\s+(\d+)$",
        r"^(?:kimore_)?exercise_(\d+)$",
        r"^(?:kimore_)?ex_(\d+)$",
    ):
        match = re.match(pattern, normalized)
        if match is None:
            continue
        code = match.group(1).zfill(3)
        mapped = f"kimore_exercise_{code}"
        _warn_once_for_unmapped_kimore(mapped)
        return mapped
    return None


def _warn_once_for_unmapped_kimore(name: str) -> None:
    if name in _WARNED_UNRESOLVED_KIMORE:
        return
    _WARNED_UNRESOLVED_KIMORE.add(name)
    LOGGER.warning(
        "KIMORE exercise name `%s` could not be mapped confidently to an existing PhysioMe family; preserving the raw normalized name.",
        name,
    )
