"""Feature-profile entrypoint for the ML pipeline."""

from __future__ import annotations

from .feature_profiles_data import FEATURE_PROFILES, GENERIC_KIMORE_PROFILE, FeatureProfile


def get_feature_profile(exercise_family: str) -> FeatureProfile:
    """Return the feature profile for an exercise family."""

    if exercise_family.startswith("kimore_"):
        return GENERIC_KIMORE_PROFILE
    return FEATURE_PROFILES.get(exercise_family, FeatureProfile(required_joints=[]))
