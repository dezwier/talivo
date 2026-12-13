"""Pack order: level, pack number, then the card's position in its pack."""

from factories import make_user
from sqlmodel import Session

from app.core.database import engine
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility, TopicWordType
from app.models.topic import Topic
from app.services.concept_service.pack_order import pack_keys, pack_positions, pack_rank


def _deck(session: Session, name: str) -> Topic:
    topic = Topic(name=name, visibility=TopicVisibility.PUBLIC, word_type=TopicWordType.WORDS)
    session.add(topic)
    session.flush()
    return topic


def _card(session: Session, user_id: int, term: str) -> int:
    concept = Concept(user_id=user_id, term=term)
    session.add(concept)
    session.flush()
    return int(concept.id)


def test_pack_rank_orders_levels_then_pack_numbers():
    assert pack_rank("A1.3 Vocab") == 3
    assert pack_rank("B1.10 Vocab") == 210
    assert pack_rank("B1.9 Vocab") < pack_rank("B1.10 Vocab") < pack_rank("B2.1 Vocab")
    assert pack_rank("A1 Vocab") is None
    assert pack_rank("My holiday words") is None
    assert pack_rank(None) is None


def test_a_card_in_two_packs_sorts_by_its_lowest_place():
    with Session(engine) as session:
        user = make_user(session, prefix="packkeys")
        a1 = _deck(session, "A1.2 Vocab")
        b1 = _deck(session, "B1.1 Vocab")
        card = _card(session, user.id, "bank")
        session.add(ConceptTopic(concept_id=card, topic_id=b1.id, position=4))
        session.add(ConceptTopic(concept_id=card, topic_id=a1.id, position=17))
        session.flush()

        assert pack_keys(session, [card]) == {card: 2 * 1000 + 17}


def test_cards_without_a_place_have_no_key():
    with Session(engine) as session:
        user = make_user(session, prefix="packnokey")
        mine = _deck(session, "My holiday words")
        pack = _deck(session, "A1.1 Vocab")
        in_user_deck = _card(session, user.id, "beach")
        unplaced = _card(session, user.id, "sand")
        session.add(ConceptTopic(concept_id=in_user_deck, topic_id=mine.id, position=1))
        session.add(ConceptTopic(concept_id=unplaced, topic_id=pack.id))
        session.flush()

        assert pack_keys(session, [in_user_deck, unplaced]) == {}


def test_pack_positions_give_the_place_in_the_lowest_pack():
    with Session(engine) as session:
        user = make_user(session, prefix="packpos")
        a1 = _deck(session, "A1.2 Vocab")
        b1 = _deck(session, "B1.1 Vocab")
        mine = _deck(session, "My holiday words")
        card = _card(session, user.id, "bank")
        loose = _card(session, user.id, "beach")
        session.add(ConceptTopic(concept_id=card, topic_id=b1.id, position=4))
        session.add(ConceptTopic(concept_id=card, topic_id=a1.id, position=17))
        session.add(ConceptTopic(concept_id=loose, topic_id=mine.id))
        session.flush()

        assert pack_positions(session, [card, loose]) == {card: 17}


def test_a_private_deck_named_like_a_pack_is_not_a_pack():
    with Session(engine) as session:
        user = make_user(session, prefix="packprivate")
        private = Topic(name="A1.1 Vocab", visibility=TopicVisibility.PRIVATE, word_type=TopicWordType.WORDS)
        session.add(private)
        session.flush()
        card = _card(session, user.id, "secret")
        session.add(ConceptTopic(concept_id=card, topic_id=private.id, position=1))
        session.flush()

        assert pack_keys(session, [card]) == {}
