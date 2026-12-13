"""Dictionary sort ``pack``: cards in pack order, cards outside any pack last."""

import uuid

from factories import ensure_script, learn_in
from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility, TopicWordType
from app.models.topic import Topic
from tests.lessons.conftest import FILTER_CONFIG
from tests.lessons.helpers import _create_concept_unit


def _place(session: Session, concept_id: int, pack: str, position: int) -> None:
    topic = session.exec(select(Topic).where(Topic.name == pack)).first()
    if topic is None:
        topic = Topic(name=pack, visibility=TopicVisibility.PUBLIC, word_type=TopicWordType.WORDS)
        session.add(topic)
        session.flush()
    session.add(ConceptTopic(concept_id=concept_id, topic_id=topic.id, position=position))
    session.commit()


def test_pack_sort_follows_pack_then_position(client: TestClient, test_user):
    user, headers = test_user
    tag = f"pk{uuid.uuid4().hex[:6]}"
    with Session(engine) as session:
        learn_in(session, user.id)
        ensure_script(session, "en", script_id=1)
        # Created in an order that is neither alphabetical nor pack order.
        for name, pack, position in (
            ("c", "A1.2 Vocab", 1),
            ("a", None, None),
            ("d", "A1.1 Vocab", 2),
            ("b", "A1.1 Vocab", 1),
        ):
            concept_id, _ = _create_concept_unit(
                session, user.id, term=f"{tag}{name}", with_user_lemma_script=False, script_id=1
            )
            if pack:
                _place(session, concept_id, pack, position)

    response = client.post(
        "/api/v1/dictionary",
        json={
            "filter_config": {**FILTER_CONFIG, "user_id": user.id, "search": tag, "only_own_concepts": True},
            "page": 1,
            "page_size": 20,
            "sort_by": "pack",
        },
        headers=headers,
    )

    assert response.status_code == 200, response.text
    terms = [item["concept_term"] for item in response.json()["items"]]
    assert terms == [f"{tag}b", f"{tag}d", f"{tag}c", f"{tag}a"]


def test_cards_outside_packs_come_by_their_date_old_to_new_then_the_undated(client: TestClient, test_user):
    """Sentences have no number: those with a date (the photo's) follow it, oldest first."""
    from datetime import datetime

    from app.models.concept import Concept

    user, headers = test_user
    tag = f"dt{uuid.uuid4().hex[:6]}"
    with Session(engine) as session:
        learn_in(session, user.id)
        ensure_script(session, "en", script_id=1)
        for name, pack, date in (
            ("undated", None, None),
            ("new", None, datetime(2026, 5, 2)),
            ("packed", "A1.1 Vocab", datetime(2020, 1, 1)),
            ("old", None, datetime(2024, 3, 9)),
        ):
            concept_id, _ = _create_concept_unit(
                session, user.id, term=f"{tag}{name}", with_user_lemma_script=False, script_id=1
            )
            session.get(Concept, concept_id).photo_created_at = date
            session.commit()
            if pack:
                _place(session, concept_id, pack, 7)

    response = client.post(
        "/api/v1/dictionary",
        json={
            "filter_config": {**FILTER_CONFIG, "user_id": user.id, "search": tag, "only_own_concepts": True},
            "page": 1,
            "page_size": 20,
            "sort_by": "pack",
        },
        headers=headers,
    )

    assert response.status_code == 200, response.text
    terms = [item["concept_term"] for item in response.json()["items"]]
    assert terms == [f"{tag}packed", f"{tag}old", f"{tag}new", f"{tag}undated"]
