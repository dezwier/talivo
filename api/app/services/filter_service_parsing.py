"""Filter query parameter parsing helpers.

Extracted from ``filter_service`` to keep query-construction code focused.
"""

from typing import List, Optional

from fastapi import HTTPException, status

from app.schemas.filter import FilterConfig


def parse_visible_languages(visible_languages: Optional[str]) -> Optional[List[str]]:
    """Parse visible_languages parameter into a list of language codes."""
    if not visible_languages:
        return None
    return [lang.strip().lower() for lang in visible_languages.split(",") if lang.strip()]


def parse_topic_ids(topic_ids: Optional[str]) -> Optional[List[int]]:
    """Parse topic_ids parameter into a list of topic IDs."""
    if topic_ids is None:
        return None
    if not topic_ids.strip():
        return []
    try:
        return [int(tid.strip()) for tid in topic_ids.split(",") if tid.strip()]
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="topic_ids must be comma-separated integers",
        ) from exc


def parse_leitner_bins(leitner_bins: Optional[str]) -> Optional[List[int]]:
    """Parse leitner_bins parameter into a list of bin numbers."""
    if not leitner_bins:
        return None
    try:
        return [int(bin_str.strip()) for bin_str in leitner_bins.split(",") if bin_str.strip()]
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="leitner_bins must be comma-separated integers",
        ) from exc


def parse_learning_status(learning_status: Optional[str]) -> Optional[List[str]]:
    """Parse learning_status parameter into normalized status values."""
    if not learning_status:
        return None
    status_list = [s.strip().lower() for s in learning_status.split(",") if s.strip()]
    valid_statuses = {"new", "due", "practiced", "graduated"}
    normalized = ["practiced" if s == "learned" else s for s in status_list]
    for status_value in normalized:
        if status_value not in valid_statuses:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=(
                    f"Invalid learning_status: {status_value}. "
                    "Must be one of: new, due, practiced, graduated"
                ),
            )
    return normalized


def parse_card_kinds(card_kinds: Optional[str]) -> Optional[List[str]]:
    """Parse card_kinds parameter into normalized words/sentences values."""
    if not card_kinds:
        return None
    kind_list = [s.strip().lower() for s in card_kinds.split(",") if s.strip()]
    valid_kinds = {"words", "sentences"}
    for kind in kind_list:
        if kind not in valid_kinds:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=(
                    f"Invalid card_kinds: {kind}. "
                    "Must be one of: words, sentences"
                ),
            )
    return kind_list


def parse_filter_config(filter_config: FilterConfig) -> dict:
    """Parse FilterConfig into internal representation with parsed values."""
    return {
        "user_id": filter_config.user_id,
        "visible_language_codes": parse_visible_languages(filter_config.visible_languages),
        "topic_id_list": parse_topic_ids(filter_config.topic_ids),
        "available_topic_id_list": parse_topic_ids(
            getattr(filter_config, "available_topic_ids", None)
        ),
        "include_without_topic": filter_config.include_without_topic,
        "has_images": filter_config.has_images,
        "has_audio": filter_config.has_audio,
        "is_complete": filter_config.is_complete,
        "search": filter_config.search,
        "leitner_bin_list": parse_leitner_bins(filter_config.leitner_bins),
        "learning_status_list": parse_learning_status(filter_config.learning_status),
        "card_kind_list": parse_card_kinds(getattr(filter_config, "card_kinds", None)),
        "only_own_concepts": getattr(filter_config, "only_own_concepts", None),
    }
