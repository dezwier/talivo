"""Public subscribed topics include all concepts in the deck, not only owner-created cards."""
import uuid

from sqlmodel import Session, select

from app.core.database import engine
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility
from app.models.models import Concept, Topic, User, UserTopic
from app.schemas.filter import FilterConfig
from app.services.filter_service.queries import build_filtered_query
from conftest import _create_user


def test_subscribed_public_topic_counts_all_concepts_in_topic():
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(
            session, f"deck_owner_{suffix}", f"deck_owner_{suffix}@example.com"
        )
        subscriber = _create_user(
            session,
            f"deck_sub_{suffix}",
            f"deck_sub_{suffix}@example.com",
        )
        topic = Topic(
            name=f"Public Deck {suffix}",
            visibility=TopicVisibility.PUBLIC,
        )
        session.add(topic)
        session.flush()
        session.add(
            UserTopic(
                user_id=owner.id,
                topic_id=topic.id,
                owner=True,
                subscribed=False,
            )
        )
        session.add(
            UserTopic(
                user_id=subscriber.id,
                topic_id=topic.id,
                owner=False,
                subscribed=True,
            )
        )
        other_author = _create_user(
            session,
            f"other_{suffix}",
            f"other_{suffix}@example.com",
        )
        owner_card = Concept(user_id=owner.id, term=f"owner_{suffix}")
        other_card = Concept(user_id=other_author.id, term=f"other_{suffix}")
        session.add(owner_card)
        session.add(other_card)
        session.flush()
        session.add(ConceptTopic(concept_id=owner_card.id, topic_id=topic.id))
        session.add(ConceptTopic(concept_id=other_card.id, topic_id=topic.id))
        session.commit()
        topic_id = topic.id
        subscriber_id = subscriber.id
        owner_card_id = owner_card.id
        other_card_id = other_card.id

    with Session(engine) as session:
        config = FilterConfig(
            user_id=subscriber_id,
            topic_ids=str(topic_id),
            include_without_topic=False,
        )
        query = build_filtered_query(config)
        concepts = session.exec(query).all()
        concept_ids = {c.id for c in concepts}

    assert owner_card_id in concept_ids
    assert other_card_id in concept_ids, f"got {concept_ids}"
