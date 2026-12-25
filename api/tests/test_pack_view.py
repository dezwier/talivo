"""pack_links: concept_topic as one learning language sees it."""

import uuid

from factories import ensure_lang, ensure_script
from sqlmodel import Session, select

from app.core.database import engine
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility, TopicWordType
from app.models.models import Lemma, PackLanguageOrder
from app.models.topic import Topic
from app.services.pack_view import UNPLACED_POSITION, forget_ordered_languages, pack_links
from tests.lessons.helpers import _create_concept_unit


def _pack(session: Session, name: str) -> int:
    topic = session.exec(select(Topic).where(Topic.name == name)).first()
    if topic is None:
        topic = Topic(name=name, visibility=TopicVisibility.PUBLIC, word_type=TopicWordType.WORDS)
        session.add(topic)
        session.flush()
    return int(topic.id)


def _card(session: Session, user_id: int, topic_id: int, position: int, places=(None,), language="fr") -> int:
    """A card in a shared pack with one lemma of ``language`` per place given."""
    concept_id, _ = _create_concept_unit(
        session, user_id, term=f"pv{uuid.uuid4().hex[:8]}", with_user_lemma_script=False, script_id=1
    )
    session.add(ConceptTopic(concept_id=concept_id, topic_id=topic_id, position=position))
    for place in places:
        session.add(Lemma(concept_id=concept_id, language_code=language, pack_place=place))
    session.commit()
    return concept_id


def _order(session: Session, language: str, first: int, second: int) -> None:
    session.add(PackLanguageOrder(language_code=language, topic_id=first, band="A1", first_place=1))
    session.add(PackLanguageOrder(language_code=language, topic_id=second, band="A1", first_place=101, is_last=True))
    session.commit()
    forget_ordered_languages()


def _rows(session: Session, language, concept_ids) -> set[tuple]:
    view = pack_links(language)
    return {
        tuple(row)
        for row in session.exec(
            select(view.c.concept_id, view.c.topic_id, view.c.position).where(view.c.concept_id.in_(concept_ids))
        ).all()
    }


def _setup(session: Session, user_id: int):
    ensure_script(session, "en", script_id=1)
    ensure_lang(session, "fr")
    return _pack(session, "A1.1 Vocab"), _pack(session, "A1.2 Vocab")


def test_none_is_the_shared_table():
    assert pack_links(None) is ConceptTopic.__table__
    assert pack_links(" ") is ConceptTopic.__table__


def test_language_without_order_matches_shared(test_user):
    user, _ = test_user
    with Session(engine) as session:
        first, second = _setup(session, user.id)
        card = _card(session, user.id, first, 7, places=(150,))
        _order(session, "fr", first, second)
        assert _rows(session, "nl", [card]) == {(card, first, 7)}


def test_placed_card_moves_pack_and_position(test_user):
    user, _ = test_user
    with Session(engine) as session:
        first, second = _setup(session, user.id)
        moved = _card(session, user.id, first, 1, places=(101,))
        stays = _card(session, user.id, second, 5, places=(100,))
        _order(session, "fr", first, second)
        assert _rows(session, "fr", [moved, stays]) == {(moved, second, 1), (stays, first, 100)}


def test_card_without_place_joins_last_pack(test_user):
    user, _ = test_user
    with Session(engine) as session:
        first, second = _setup(session, user.id)
        no_place = _card(session, user.id, first, 3, places=(None,))
        no_lemma = _card(session, user.id, first, 4, places=())
        beyond = _card(session, user.id, first, 5, places=(999,))
        _order(session, "fr", first, second)
        assert _rows(session, "fr", [no_place, no_lemma, beyond]) == {
            (no_place, second, UNPLACED_POSITION),
            (no_lemma, second, UNPLACED_POSITION),
            (beyond, second, UNPLACED_POSITION),
        }


def test_two_lemmas_lowest_place_once(test_user):
    user, _ = test_user
    with Session(engine) as session:
        first, second = _setup(session, user.id)
        card = _card(session, user.id, second, 1, places=(140, 20, None))
        _order(session, "fr", first, second)
        assert _rows(session, "fr", [card]) == {(card, first, 20)}


def test_other_decks_unchanged(test_user):
    user, _ = test_user
    with Session(engine) as session:
        first, second = _setup(session, user.id)
        other = _pack(session, "A2.1 Vocab")
        card = _card(session, user.id, other, 9, places=(5,))
        session.add(ConceptTopic(concept_id=card, topic_id=first, position=2))
        own = _card(session, user.id, other, 4, places=(6,))
        _order(session, "fr", first, second)
        # In the level: its place decides the A1 pack; its other deck stays as it is.
        assert _rows(session, "fr", [card]) == {(card, other, 9), (card, first, 5)}
        # Not in the level: a place alone puts it in no pack.
        assert _rows(session, "fr", [own]) == {(own, other, 4)}
