"""Utilities for parsing and normalizing learning-status filters."""

from typing import Optional


ALLOWED_LEARNING_STATUSES = {"new", "due", "practiced", "graduated"}


def parse_selected_learning_statuses(learning_status: Optional[str]) -> Optional[set[str]]:
    """
    Parse CSV learning status values into a validated set.

    Returns None when no status filter should be applied:
    - empty input
    - all statuses selected
    - only invalid values provided
    """
    if not learning_status:
        return None

    selected = {
        token.strip().lower()
        for token in learning_status.split(",")
        if token and token.strip()
    }
    selected = {token for token in selected if token in ALLOWED_LEARNING_STATUSES}

    if not selected or selected == ALLOWED_LEARNING_STATUSES:
        return None

    return selected
