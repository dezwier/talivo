"""Topic filter helpers for grammar_breakdown_prefill."""

import uuid

from conftest import _create_user
from sqlmodel import Session

from app.core.database import engine
from app.crons.topic_filter import filter_lemma_native_pairs_by_topics, lemma_ids_on_topics
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility
from app.models.language import Language
from app.models.lemma import Lemma
from app.models.topic import Topic


def test_filter_lemma_native_pairs_by_topics():
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        user = _create_user(
            session,
            username=f"gb_topic_{suffix}",
            email=f"gb_topic_{suffix}@example.com",
        )
        topic_a = Topic(name=f"GB A {suffix}", visibility=TopicVisibility.PUBLIC)
        topic_b = Topic(name=f"GB B {suffix}", visibility=TopicVisibility.PUBLIC)
        session.add(topic_a)
        session.add(topic_b)
        session.flush()

        if session.get(Language, "en") is None:
            session.add(Language(code="en", name="English"))

        concept_a = Concept(user_id=user.id, term=f"a-{suffix}")
        concept_b = Concept(user_id=user.id, term=f"b-{suffix}")
        session.add(concept_a)
        session.add(concept_b)
        session.flush()

        lemma_a = Lemma(concept_id=concept_a.id, language_code="en")
        lemma_b = Lemma(concept_id=concept_b.id, language_code="en")
        session.add(lemma_a)
        session.add(lemma_b)
        session.flush()

        session.add(ConceptTopic(concept_id=concept_a.id, topic_id=topic_a.id))
        session.add(ConceptTopic(concept_id=concept_b.id, topic_id=topic_b.id))
        session.commit()

        topic_a_id = topic_a.id
        lemma_a_id = lemma_a.id
        lemma_b_id = lemma_b.id

    pairs = [(lemma_a_id, "en", "nl"), (lemma_b_id, "en", "nl")]
    with Session(engine) as session:
        filtered = filter_lemma_native_pairs_by_topics(session, pairs, {topic_a_id})
        on_topic = lemma_ids_on_topics(session, {lemma_a_id, lemma_b_id}, {topic_a_id})

    assert on_topic == {lemma_a_id}
    assert filtered == [(lemma_a_id, "en", "nl")]
