"""Regression: DELETE /topics/{id}?delete_cards=true must not over-delete."""

from __future__ import annotations

import uuid

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.security import create_access_token
from app.models.enums import TopicVisibility
from app.models.models import (
    Concept,
    ConceptTopic,
    Language,
    Lemma,
    Script,
    Topic,
    UserLemmaScript,
    UserTopic,
)
from conftest import _create_user, engine


def _auth_headers(user_id: int) -> dict[str, str]:
    return {"Authorization": f"Bearer {create_access_token(data={'sub': str(user_id)})}"}


def _ensure_latin_script(session: Session) -> int:
    latin = session.exec(select(Script).where(Script.code == "latin")).first()
    if latin is None:
        latin = Script(code="latin", name="Latin", type="alphabet")
        session.add(latin)
        session.flush()
    return int(latin.id)


def test_delete_topic_with_delete_cards_preserves_multi_topic_card(
    client: TestClient,
):
    """Cards in another topic must stay; only the deleted topic link is removed."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        if session.exec(select(Language).where(Language.code == "en")).first() is None:
            session.add(Language(code="en", name="English (British)"))
            session.flush()

        owner = _create_user(session, f"tdc_o_{suffix}", f"tdc_o_{suffix}@example.com")
        learner = _create_user(session, f"tdc_l_{suffix}", f"tdc_l_{suffix}@example.com")
        latin_id = _ensure_latin_script(session)

        topic_a = Topic(name=f"Deck A {suffix}", visibility=TopicVisibility.PRIVATE)
        topic_b = Topic(name=f"Deck B {suffix}", visibility=TopicVisibility.PRIVATE)
        session.add_all([topic_a, topic_b])
        session.flush()

        for topic in (topic_a, topic_b):
            session.add(
                UserTopic(
                    user_id=owner.id,
                    topic_id=topic.id,
                    owner=True,
                    liked=False,
                    subscribed=False,
                    shared=False,
                )
            )

        shared = Concept(user_id=owner.id, term=f"shared_{suffix}")
        exclusive = Concept(user_id=owner.id, term=f"exclusive_{suffix}")
        session.add_all([shared, exclusive])
        session.flush()

        session.add(ConceptTopic(concept_id=shared.id, topic_id=topic_a.id))
        session.add(ConceptTopic(concept_id=shared.id, topic_id=topic_b.id))
        session.add(ConceptTopic(concept_id=exclusive.id, topic_id=topic_a.id))

        shared_lemma = Lemma(
            concept_id=shared.id,
            language_code="en",
            entry_kind="word",
            status="active",
            source="test",
        )
        exclusive_lemma = Lemma(
            concept_id=exclusive.id,
            language_code="en",
            entry_kind="word",
            status="active",
            source="test",
        )
        session.add_all([shared_lemma, exclusive_lemma])
        session.flush()

        session.add(
            UserLemmaScript(
                user_id=learner.id,
                lemma_id=shared_lemma.id,
                script_id=latin_id,
                leitner_bin=3,
            )
        )
        session.add(
            UserLemmaScript(
                user_id=learner.id,
                lemma_id=exclusive_lemma.id,
                script_id=latin_id,
                leitner_bin=2,
            )
        )
        session.commit()

        topic_a_id = topic_a.id
        topic_b_id = topic_b.id
        shared_id = shared.id
        exclusive_id = exclusive.id
        shared_lemma_id = shared_lemma.id
        exclusive_lemma_id = exclusive_lemma.id
        owner_id = owner.id
        learner_id = learner.id

    response = client.delete(
        f"/api/v1/topics/{topic_a_id}",
        params={"delete_cards": True},
        headers=_auth_headers(owner_id),
    )
    assert response.status_code == 204

    with Session(engine) as session:
        assert session.get(Topic, topic_a_id) is None
        assert session.get(Topic, topic_b_id) is not None

        # Exclusive-to-A card is hard-deleted with its SRS.
        assert session.get(Concept, exclusive_id) is None
        assert (
            session.exec(
                select(UserLemmaScript).where(
                    UserLemmaScript.user_id == learner_id,
                    UserLemmaScript.lemma_id == exclusive_lemma_id,
                )
            ).first()
            is None
        )

        # Multi-topic card remains in B with learner SRS intact.
        assert session.get(Concept, shared_id) is not None
        assert (
            session.exec(
                select(ConceptTopic).where(
                    ConceptTopic.concept_id == shared_id,
                    ConceptTopic.topic_id == topic_b_id,
                )
            ).first()
            is not None
        )
        assert (
            session.exec(
                select(ConceptTopic).where(
                    ConceptTopic.concept_id == shared_id,
                    ConceptTopic.topic_id == topic_a_id,
                )
            ).first()
            is None
        )
        preserved = session.exec(
            select(UserLemmaScript).where(
                UserLemmaScript.user_id == learner_id,
                UserLemmaScript.lemma_id == shared_lemma_id,
            )
        ).first()
        assert preserved is not None
        assert preserved.leitner_bin == 3


def test_delete_topic_without_delete_cards_unlinks_only(client: TestClient):
    """Default delete removes the topic membership but keeps exclusive cards."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(session, f"tdc2_o_{suffix}", f"tdc2_o_{suffix}@example.com")
        topic = Topic(name=f"Keep Cards {suffix}", visibility=TopicVisibility.PRIVATE)
        session.add(topic)
        session.flush()
        session.add(
            UserTopic(
                user_id=owner.id,
                topic_id=topic.id,
                owner=True,
                liked=False,
                subscribed=False,
                shared=False,
            )
        )
        concept = Concept(user_id=owner.id, term=f"keep_{suffix}")
        session.add(concept)
        session.flush()
        session.add(ConceptTopic(concept_id=concept.id, topic_id=topic.id))
        session.commit()
        topic_id = topic.id
        concept_id = concept.id
        owner_id = owner.id

    response = client.delete(
        f"/api/v1/topics/{topic_id}",
        headers=_auth_headers(owner_id),
    )
    assert response.status_code == 204

    with Session(engine) as session:
        assert session.get(Topic, topic_id) is None
        assert session.get(Concept, concept_id) is not None
        assert (
            session.exec(
                select(ConceptTopic).where(ConceptTopic.concept_id == concept_id)
            ).first()
            is None
        )
