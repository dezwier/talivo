"""Prompt helpers for image_service."""

from typing import Optional

from app.llm_config import load_config

# Delimiter: static image instructions first, variable term/meaning after (implicit-cache friendly).
_IMAGE_SOURCE_DELIM = "\n\n---\n\nSubject to illustrate:\n\n"

_IMAGE_STATIC_PREFIX = load_config("images")["concept"]


def build_image_static_user_prefix() -> str:
    """Stable image prompt prefix (identical bytes for every concept image)."""
    return _IMAGE_STATIC_PREFIX


def build_image_dynamic_user_suffix(
    term: str,
    description: Optional[str] = None,
    topic_description: Optional[str] = None,
) -> str:
    """Variable tail: term/meaning/context (most specific fields last)."""
    parts: list[str] = []
    if topic_description and topic_description.strip():
        parts.append(
            f"Consider following context when illustrating the term below: {topic_description.strip()}"
        )
    if description and description.strip():
        parts.append(f"Use this meaning: {description.strip()}")
    parts.append(f"Term or phrase: {term.strip()}")
    return "\n\n".join(parts)


def build_image_prompt(
    term: str,
    description: Optional[str] = None,
    topic_description: Optional[str] = None,
) -> str:
    """Build the full image prompt (static prefix, then delimiter, then dynamic suffix)."""
    static_prefix = build_image_static_user_prefix()
    dynamic_suffix = build_image_dynamic_user_suffix(
        term,
        description=description,
        topic_description=topic_description,
    )
    return f"{static_prefix}{_IMAGE_SOURCE_DELIM}{dynamic_suffix}"
