"""Pack decks (A1.1 Vocab, A1.2 Vocab, ...): CEFR alignment and starter decks."""

from factories import make_user
from sqlmodel import Session, select

from app.core.database import engine
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility, TopicWordType
from app.models.topic import Topic
from app.models.user_topic import UserTopic
from app.services.concept_service.cefr_topics import (
    align_concept_cefr_and_topics,
    find_cefr_vocab_topic,
    pack_number,
    parse_cefr_vocab_topic_name,
)
from app.services.topic_service.default_subscriptions import (
    ensure_default_topic_subscriptions,
)


def _deck(session: Session, name: str) -> Topic:
    topic = Topic(name=name, visibility=TopicVisibility.PUBLIC, word_type=TopicWordType.WORDS)
    session.add(topic)
    session.flush()
    return topic


def _deck_ids(session: Session, concept_id: int) -> set[int]:
    rows = session.exec(select(ConceptTopic).where(ConceptTopic.concept_id == concept_id)).all()
    return {int(row.topic_id) for row in rows}


def test_pack_names_belong_to_their_band():
    assert parse_cefr_vocab_topic_name("A1.3 Vocab") == "A1"
    assert parse_cefr_vocab_topic_name("b2.10 vocab") == "B2"
    assert parse_cefr_vocab_topic_name("A1 Vocab") == "A1"
    assert parse_cefr_vocab_topic_name("A1.3 Words") is None
    assert pack_number("C1.10 Vocab") == 10
    assert pack_number("C1 Vocab") is None


def test_a_band_split_into_packs_takes_new_cards_in_its_last_pack():
    with Session(engine) as session:
        _deck(session, "B1.2 Vocab")
        last = _deck(session, "B1.10 Vocab")
        _deck(session, "B1.9 Vocab")
        assert find_cefr_vocab_topic(session, "B1").id == last.id


def test_a_card_already_in_a_pack_of_its_band_stays_there():
    with Session(engine) as session:
        user = make_user(session, prefix="packs")
        first = _deck(session, "A2.1 Vocab")
        _deck(session, "A2.7 Vocab")
        b1 = _deck(session, "B1.1 Vocab")
        concept = Concept(user_id=user.id, term="window", cefr="A2")
        session.add(concept)
        session.flush()
        session.add(ConceptTopic(concept_id=concept.id, topic_id=first.id))
        session.flush()

        align_concept_cefr_and_topics(session, concept, cefr_is_authoritative=True)
        assert _deck_ids(session, concept.id) == {first.id}

        concept.cefr = "B1"
        align_concept_cefr_and_topics(session, concept, cefr_is_authoritative=True)
        session.flush()
        assert _deck_ids(session, concept.id) == {b1.id}


def test_new_users_get_every_a1_pack():
    with Session(engine) as session:
        packs = [_deck(session, f"A1.{n} Vocab") for n in (1, 2, 3, 4, 5)]
        _deck(session, "A2.1 Vocab")
        session.commit()
        user = make_user(session, prefix="packstarter")

        ensure_default_topic_subscriptions(session, user.id)

        followed = {
            int(row.topic_id)
            for row in session.exec(
                select(UserTopic).where(UserTopic.user_id == user.id, UserTopic.subscribed == True)  # noqa: E712
            ).all()
        }
        assert followed == {pack.id for pack in packs}
