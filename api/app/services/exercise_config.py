"""
Exercise configuration for different card modes.
"""
from typing import Any, List, Optional

from app.services.platform_config import get_exercise_config as _get_exercise_config


def get_exercise_config(card_mode: str, lesson_flow: Optional[str] = None) -> List[dict[str, Any]]:
    """
    Get exercise configuration for a given card mode.

    Args:
        card_mode: 'new' or 'learned'
        lesson_flow: optional 'drawer_single' or 'practice_swipe'

    Returns:
        List of exercise configuration entries
    """
    return _get_exercise_config(card_mode, lesson_flow=lesson_flow)
