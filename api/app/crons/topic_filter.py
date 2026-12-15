"""Topic names for the prefill jobs: their params resolved to topic ids, and the level order."""

from __future__ import annotations

import re

from sqlalchemy import func, select
from sqlmodel import Session

from app.models.topic import Topic


def topic_level_key(name: str | None) -> tuple:
    """Sort key putting topics in level order: "A1.1 Vocab" < "A1.2 Vocab" < "A1.10 Vocab" <
    "A2 Vocab" (numbers compare as numbers). No topic sorts last."""
    text = (name or "").strip().lower()
    if not text:
        return (1, ())
    return (0, tuple(int(p) if p.isdigit() else p for p in re.split(r"(\d+)", text)))


def _topic_ids_matching_name_pattern(session: Session, token: str) -> set[int]:
    """Resolve a topic name token: exact match first, else case-insensitive regex."""
    exact_rows = session.exec(
        select(Topic.id).where(func.lower(func.trim(Topic.name)) == token.lower())
    ).all()
    if exact_rows:
        return {int(row[0]) for row in exact_rows if row[0] is not None}

    try:
        pattern = re.compile(token, re.IGNORECASE)
    except re.error as exc:
        raise ValueError(f"invalid topic name regex {token!r}: {exc}") from exc

    matched: set[int] = set()
    for topic_id_raw, name_raw in session.exec(select(Topic.id, Topic.name)).all():
        if topic_id_raw is None:
            continue
        name = (name_raw or "").strip()
        if name and pattern.search(name):
            matched.add(int(topic_id_raw))
    return matched


def resolve_topic_filter(session: Session, topics: list[str | int]) -> set[int]:
    """Resolve topic ids, exact names, or regex patterns to topic ids."""
    resolved: set[int] = set()
    unknown_ids: list[int] = []
    unknown_names: list[str] = []

    for raw in topics:
        token = str(raw).strip()
        if not token:
            continue
        if token.isdigit():
            topic_id = int(token)
            if session.get(Topic, topic_id) is None:
                unknown_ids.append(topic_id)
                continue
            resolved.add(topic_id)
            continue

        matches = _topic_ids_matching_name_pattern(session, token)
        if not matches:
            unknown_names.append(token)
            continue
        resolved.update(matches)

    if unknown_ids or unknown_names:
        parts: list[str] = []
        if unknown_ids:
            parts.append(f"unknown topic id(s): {', '.join(str(i) for i in unknown_ids)}")
        if unknown_names:
            parts.append(f"unknown topic name(s): {', '.join(repr(n) for n in unknown_names)}")
        raise ValueError("; ".join(parts))

    if not resolved:
        raise ValueError("topics list did not resolve to any topic ids")

    return resolved
