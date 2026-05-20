"""Tests for shared cron topic id/name/regex resolution."""

from __future__ import annotations

import uuid

import pytest
from sqlmodel import Session

from app.core.database import engine
from app.crons.topic_filter import resolve_topic_filter
from app.models.enums import TopicVisibility
from app.models.topic import Topic


def test_resolve_topic_filter_accepts_id_and_name():
    suffix = uuid.uuid4().hex[:8]
    topic_name = f"Filter Deck {suffix}"
    with Session(engine) as session:
        topic = Topic(name=topic_name, visibility=TopicVisibility.PUBLIC)
        session.add(topic)
        session.commit()
        session.refresh(topic)
        topic_id = topic.id

    with Session(engine) as session:
        by_id = resolve_topic_filter(session, [str(topic_id)])
        by_name = resolve_topic_filter(session, [topic_name])
        mixed = resolve_topic_filter(session, [topic_id, topic_name])

    assert by_id == {topic_id}
    assert by_name == {topic_id}
    assert mixed == {topic_id}


def test_resolve_topic_filter_regex_matches_multiple_topics():
    suffix = uuid.uuid4().hex[:8]
    prefix = f"Oxford A1 {suffix}"
    with Session(engine) as session:
        nouns = Topic(name=f"{prefix} - Nouns", visibility=TopicVisibility.PUBLIC)
        verbs = Topic(name=f"{prefix} - Verbs", visibility=TopicVisibility.PUBLIC)
        other = Topic(name=f"Vocab B2 {suffix}", visibility=TopicVisibility.PUBLIC)
        session.add_all([nouns, verbs, other])
        session.commit()
        session.refresh(nouns)
        session.refresh(verbs)
        session.refresh(other)

    pattern = f"^{prefix} - .*"
    with Session(engine) as session:
        resolved = resolve_topic_filter(session, [pattern])

    assert resolved == {nouns.id, verbs.id}


def test_resolve_topic_filter_exact_name_wins_over_regex():
    suffix = uuid.uuid4().hex[:8]
    literal = f"Topic.* {suffix}"
    with Session(engine) as session:
        topic = Topic(name=literal, visibility=TopicVisibility.PUBLIC)
        session.add(topic)
        session.commit()
        session.refresh(topic)

    with Session(engine) as session:
        resolved = resolve_topic_filter(session, [literal])

    assert resolved == {topic.id}


def test_resolve_topic_filter_unknown_name_raises():
    with Session(engine) as session:
        with pytest.raises(ValueError, match="unknown topic name"):
            resolve_topic_filter(session, [f"Missing Topic {uuid.uuid4().hex}"])


def test_resolve_topic_filter_invalid_regex_raises():
    with Session(engine) as session:
        with pytest.raises(ValueError, match="invalid topic name regex"):
            resolve_topic_filter(session, ["[unclosed"])
