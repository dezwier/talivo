"""Public subscribed topics include all concepts in the deck, not only owner-created cards."""
import uuid

from factories import make_user
from sqlmodel import Session

from app.core.database import engine
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility
from app.models.models import Concept, Topic, UserTopic
from app.schemas.filter import FilterConfig
from app.services.filter_service.queries import build_filtered_query


def test_subscribed_public_topic_counts_all_concepts_in_topic():
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = make_user(session, prefix="deck_owner")
        subscriber = make_user(session, prefix="deck_sub")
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
        other_author = make_user(session, prefix="other")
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


def test_own_card_on_unfollowed_public_deck_leaves_the_dictionary():
    """Unfollowing a word deck takes its cards away, also the ones the user wrote; a selected deck
    is then not padded with them as cards 'on no visible deck'."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        deck_owner = make_user(session, prefix="pack_owner")
        user = make_user(session, prefix="pack_writer")
        followed = Topic(name=f"A1.1 {suffix}", visibility=TopicVisibility.PUBLIC)
        unfollowed = Topic(name=f"A1.2 {suffix}", visibility=TopicVisibility.PUBLIC)
        session.add(followed)
        session.add(unfollowed)
        session.flush()
        for topic in (followed, unfollowed):
            session.add(UserTopic(user_id=deck_owner.id, topic_id=topic.id, owner=True))
        session.add(UserTopic(user_id=user.id, topic_id=followed.id, subscribed=True))
        session.add(UserTopic(user_id=user.id, topic_id=unfollowed.id, subscribed=False))
        in_followed = Concept(user_id=user.id, term=f"followed_{suffix}")
        in_unfollowed = Concept(user_id=user.id, term=f"unfollowed_{suffix}")
        no_deck = Concept(user_id=user.id, term=f"nodeck_{suffix}")
        session.add_all([in_followed, in_unfollowed, no_deck])
        session.flush()
        session.add(ConceptTopic(concept_id=in_followed.id, topic_id=followed.id))
        session.add(ConceptTopic(concept_id=in_unfollowed.id, topic_id=unfollowed.id))
        session.commit()
        ids = (user.id, followed.id, in_followed.id, in_unfollowed.id, no_deck.id)
    user_id, followed_id, in_followed_id, in_unfollowed_id, no_deck_id = ids

    with Session(engine) as session:
        everything = {c.id for c in session.exec(build_filtered_query(FilterConfig(user_id=user_id))).all()}
        selected = {
            c.id
            for c in session.exec(
                build_filtered_query(
                    FilterConfig(
                        user_id=user_id,
                        topic_ids=str(followed_id),
                        available_topic_ids=str(followed_id),
                        include_without_topic=False,
                    )
                )
            ).all()
        }

    assert in_followed_id in everything and no_deck_id in everything
    assert in_unfollowed_id not in everything
    assert selected == {in_followed_id}
