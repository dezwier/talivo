"""Merging duplicate concepts: progress moves to the kept card, the packs are full again."""
from datetime import datetime

from factories import ensure_lang, ensure_script
from sqlmodel import Session, select

from app.core.database import engine
from app.models.enums import TopicVisibility, TopicWordType
from app.models.models import (
    Concept,
    ConceptTopic,
    Exercise,
    Lemma,
    LemmaScript,
    Lesson,
    PackLanguageOrder,
    Topic,
    UserLemmaScript,
)
from app.services.concept_merge import merge_concepts, place_unplaced_cards, refill_packs, renumber_language_orders
from app.services.pack_order_load import read_csv


def _pack(session: Session, name: str) -> int:
    topic = Topic(name=name, visibility=TopicVisibility.PUBLIC, word_type=TopicWordType.WORDS)
    session.add(topic)
    session.flush()
    return int(topic.id)


def _card(session: Session, user_id: int, term: str, topic_id: int, position: int, languages=("en", "fr"), place=None) -> int:
    concept = Concept(user_id=user_id, term=term, cefr="A1")
    session.add(concept)
    session.flush()
    session.add(ConceptTopic(concept_id=concept.id, topic_id=topic_id, position=position))
    for code in languages:
        lemma = Lemma(concept_id=concept.id, language_code=code, status="active", source="test",
                      pack_place=place if code == "fr" else None)
        session.add(lemma)
        session.flush()
        session.add(LemmaScript(lemma_id=lemma.id, script_id=1, text=f"{term}-{code}"))
    return int(concept.id)


def _lemma(session: Session, concept_id: int, language: str) -> int:
    return int(session.exec(select(Lemma.id).where(Lemma.concept_id == concept_id, Lemma.language_code == language)).one())


def _world(session: Session, user_id: int):
    """A1.1 with 100 cards and A2.1 with 3; card 5 of A1.1 is a copy of card 2. French has its
    own order of A1: the shared order backwards."""
    for code in ("en", "fr", "nl"):
        ensure_lang(session, code)
        ensure_script(session, code, script_id=1)
    first, second = _pack(session, "A1.1 Vocab"), _pack(session, "A2.1 Vocab")
    cards = [_card(session, user_id, f"w{n}", first, n, place=101 - n) for n in range(1, 101)]
    later = [_card(session, user_id, f"x{n}", second, n) for n in range(1, 4)]
    for concept_id in later:
        session.get(Concept, concept_id).cefr = "A2"
    session.add(PackLanguageOrder(language_code="fr", topic_id=first, band="A1", first_place=1, is_last=True))
    session.commit()
    return first, second, cards, later


def test_progress_moves_to_the_kept_card_and_the_packs_are_full_again(test_user):
    user, _ = test_user
    with Session(engine) as session:
        first, second, cards, later = _world(session, user.id)
        keep, drop = cards[1], cards[4]
        # Dutch exists only on the dropped card; the learner knows the dropped French word
        # better than the kept one, and has only the dropped English word.
        session.add(Lemma(concept_id=drop, language_code="nl", status="active", source="test"))
        kept_fr = UserLemmaScript(user_id=user.id, lemma_id=_lemma(session, keep, "fr"), script_id=1, leitner_bin=1)
        drop_fr = UserLemmaScript(user_id=user.id, lemma_id=_lemma(session, drop, "fr"), script_id=1, leitner_bin=4)
        drop_en = UserLemmaScript(user_id=user.id, lemma_id=_lemma(session, drop, "en"), script_id=1, leitner_bin=2)
        session.add_all([kept_fr, drop_fr, drop_en])
        session.flush()
        now = datetime(2026, 12, 26)
        lesson = Lesson(user_id=user.id, learning_language="fr", kind="new", start_time=now, end_time=now)
        session.add(lesson)
        session.flush()
        exercise = Exercise(user_lemma_script_id=drop_fr.id, lesson_id=lesson.id, exercise_type="Discovery",
                            result="success", start_time=now, end_time=now)
        session.add(exercise)
        session.commit()
        kept_fr_id, drop_en_id, exercise_id = kept_fr.id, drop_en.id, exercise.id
    rows = [{"keep_id": str(keep), "drop_id": str(drop)}]

    with engine.begin() as bind:
        assert merge_concepts(bind, rows) == 1
        assert refill_packs(bind) == 1
        assert renumber_language_orders(bind) >= 1

    with Session(engine) as session:
        assert session.get(Concept, drop) is None
        assert session.get(UserLemmaScript, kept_fr_id).leitner_bin == 4
        assert session.get(Exercise, exercise_id).user_lemma_script_id == kept_fr_id
        assert session.get(UserLemmaScript, drop_en_id).lemma_id == _lemma(session, keep, "en")
        assert _lemma(session, keep, "nl")
        in_first = session.exec(select(ConceptTopic).where(ConceptTopic.topic_id == first).order_by(ConceptTopic.position)).all()
        assert [link.position for link in in_first] == list(range(1, 101))
        assert in_first[-1].concept_id == later[0] and session.get(Concept, later[0]).cefr == "A1"
        in_second = session.exec(select(ConceptTopic).where(ConceptTopic.topic_id == second).order_by(ConceptTopic.position)).all()
        assert [(link.concept_id, link.position) for link in in_second] == [(later[1], 1), (later[2], 2)]
        places = session.exec(
            select(Lemma.concept_id, Lemma.pack_place).where(Lemma.language_code == "fr", Lemma.concept_id.in_(cards + later[:1]))
        ).all()
        by_place = sorted(places, key=lambda row: row[1])
        assert [place for _, place in by_place] == list(range(1, 101))
        assert by_place[0][0] == cards[99] and by_place[-1][0] == later[0]

    with engine.begin() as bind:
        assert merge_concepts(bind, rows) == 0
        assert refill_packs(bind) == 0


def test_a_card_added_to_a_pack_by_hand_takes_the_free_position_of_its_level(test_user):
    user, _ = test_user
    with Session(engine) as session:
        for code in ("en", "fr"):
            ensure_lang(session, code)
            ensure_script(session, code, script_id=1)
        first, third, next_level = _pack(session, "A1.1 Vocab"), _pack(session, "A1.3 Vocab"), _pack(session, "A2.1 Vocab")
        for n in range(1, 101):
            _card(session, user.id, f"w{n}", first, n)
            if n != 36:
                _card(session, user.id, f"y{n}", third, n)
        _card(session, user.id, "z1", next_level, 1)
        extra = _card(session, user.id, "Good morning", first, None)
        session.commit()

    with engine.begin() as bind:
        assert place_unplaced_cards(bind) == 1
        assert place_unplaced_cards(bind) == 0

    with Session(engine) as session:
        link = session.exec(select(ConceptTopic).where(ConceptTopic.concept_id == extra)).one()
        assert (link.topic_id, link.position) == (third, 36)
        for pack in (first, third):
            positions = session.exec(select(ConceptTopic.position).where(ConceptTopic.topic_id == pack)).all()
            assert sorted(positions) == list(range(1, 101))


def test_shipped_merge_list():
    rows = read_csv("concept_merges/catalogue_2026_12_26.csv")
    assert len(rows) == 41
    keeps, drops = {row["keep_id"] for row in rows}, {row["drop_id"] for row in rows}
    assert len(drops) == 41 and not keeps & drops
