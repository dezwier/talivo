"""Migration 218: 17 twins leave the A1 packs, new words take their slots, every pack keeps 100."""

import importlib.util
from datetime import datetime
from pathlib import Path

from factories import ensure_script, make_user
from sqlmodel import Session, select

from app.core.database import engine
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility, TopicWordType
from app.models.exercise import Exercise
from app.models.lemma import Lemma
from app.models.lemma_script import LemmaScript
from app.models.lesson import Lesson
from app.models.topic import Topic
from app.models.user_lemma_script import UserLemmaScript

_PATH = Path(__file__).resolve().parents[1] / "alembic" / "versions" / "218_pack_twins.py"
_spec = importlib.util.spec_from_file_location("migration_218", _PATH)
migration = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(migration)

_FILLER = 900_000
GONE = [gone for gone, *_ in migration.TWINS]
STAYS = {gone: stays for gone, stays, *_ in migration.TWINS}


def _lemma(session: Session, concept_id: int, text: str, language: str = "lt") -> int:
    lemma = Lemma(concept_id=concept_id, language_code=language, status="active", source="test")
    session.add(lemma)
    session.flush()
    session.add(LemmaScript(lemma_id=lemma.id, script_id=1, text=text))
    session.flush()
    return int(lemma.id)


def _setup(session: Session) -> dict[int, int]:
    """The packs with the twins at their slots, fillers elsewhere; the staying cards outside them
    (or in them, when the twin shares its pack). Returns concept id -> its lt lemma id."""
    ensure_script(session, "lt", script_id=1)
    lemmas: dict[int, int] = {}
    for stays in set(STAYS.values()):
        session.add(Concept(id=stays, term=f"word {stays}", cefr="A1"))
        session.flush()
        lemmas[stays] = _lemma(session, stays, f"žodis {stays}")
    slots: dict[str, dict[int, int]] = {}
    for gone, _, pack, position in migration.TWINS:
        slots.setdefault(pack, {})[position] = gone
    filler = _FILLER
    for pack, taken in slots.items():
        topic = Topic(name=f"{pack} Vocab", visibility=TopicVisibility.PUBLIC, word_type=TopicWordType.WORDS)
        session.add(topic)
        session.flush()
        for position in range(1, 101):
            concept_id = taken.get(position)
            if concept_id is None:
                filler += 1
                concept_id = filler
            session.add(Concept(id=concept_id, term=f"word {concept_id}", cefr="A1", user_id=None))
            session.flush()
            if concept_id in taken.values():
                lemmas[concept_id] = _lemma(session, concept_id, f"žodis {concept_id}")
            session.add(ConceptTopic(concept_id=concept_id, topic_id=topic.id, position=position,
                                     group_name=f"group {position}"))
    session.commit()
    return lemmas


def _pack(session: Session, pack: str) -> list[tuple[int, int, str]]:
    topic = session.exec(select(Topic).where(Topic.name == f"{pack} Vocab")).one()
    rows = session.exec(
        select(ConceptTopic.position, ConceptTopic.concept_id, ConceptTopic.group_name)
        .where(ConceptTopic.topic_id == topic.id)
        .order_by(ConceptTopic.position)
    ).all()
    return [tuple(row) for row in rows]


def test_the_lists_name_each_card_once_and_a_new_word_for_every_slot():
    assert len(GONE) == len(set(GONE)) == len(migration.NEW_WORDS) == 17
    assert set(GONE) == set(migration.NEW_WORDS)
    assert not set(GONE) & set(STAYS.values())
    slots = [(pack, position) for _, _, pack, position in migration.TWINS]
    assert len(slots) == len(set(slots))
    terms = [term.lower() for term, *_ in migration.NEW_WORDS.values()]
    assert len(terms) == len(set(terms))


def test_twins_go_their_learners_keep_progress_and_new_words_take_the_slots():
    with Session(engine) as session:
        lemmas = _setup(session)
        anna = make_user(session, prefix="anna")
        ben = make_user(session, prefix="ben")
        day, night = 51450, 50735
        # Anna learned the A1.3 "day" only: her card moves to the A1.1 one.
        moved = UserLemmaScript(user_id=anna.id, lemma_id=lemmas[day], script_id=1, leitner_bin=3)
        # Ben learned both "night" cards: his card on the one that stays wins.
        kept = UserLemmaScript(user_id=ben.id, lemma_id=lemmas[STAYS[night]], script_id=1, leitner_bin=1)
        dropped = UserLemmaScript(user_id=ben.id, lemma_id=lemmas[night], script_id=1, leitner_bin=5)
        session.add_all([moved, kept, dropped])
        session.flush()
        now = datetime(2026, 12, 1, 9, 0)
        lesson = Lesson(user_id=ben.id, learning_language="lt", kind="all", start_time=now, end_time=now)
        session.add(lesson)
        session.flush()
        exercise = Exercise(user_lemma_script_id=dropped.id, lesson_id=lesson.id, exercise_type="flashcard",
                            result="success", start_time=now, end_time=now)
        session.add(exercise)
        # Anna's own deck holds the "day" that goes: it gets the one that stays.
        own = Topic(name="My days", visibility=TopicVisibility.PRIVATE)
        session.add(own)
        session.flush()
        session.add(ConceptTopic(concept_id=day, topic_id=own.id))
        session.commit()
        moved_id, kept_id, dropped_id, exercise_id = moved.id, kept.id, dropped.id, exercise.id

        assert migration.clean(session.connection())
        session.commit()
        session.expire_all()

        for gone in GONE:
            assert session.get(Concept, gone) is None
        assert not session.exec(select(Lemma).where(Lemma.concept_id.in_(GONE))).all()
        for pack in {pack for _, _, pack, _ in migration.TWINS}:
            cards = _pack(session, pack)
            assert [position for position, _, _ in cards] == list(range(1, 101))
        for gone, _, pack, position in migration.TWINS:
            _, concept_id, group = _pack(session, pack)[position - 1]
            word = session.get(Concept, concept_id)
            assert (word.term, word.word_type, word.cefr) == (*migration.NEW_WORDS[gone][:2], "A1")
            assert group == f"group {position}"  # the slot keeps its topic group

        assert session.get(UserLemmaScript, moved_id).lemma_id == lemmas[STAYS[day]]
        assert session.get(UserLemmaScript, moved_id).leitner_bin == 3
        assert session.get(UserLemmaScript, kept_id).leitner_bin == 1
        assert session.get(UserLemmaScript, dropped_id) is None
        assert session.get(Exercise, exercise_id).user_lemma_script_id is None
        own_cards = session.exec(select(ConceptTopic.concept_id).where(ConceptTopic.topic_id == own.id)).all()
        assert list(own_cards) == [STAYS[day]]

        # Running it again changes nothing.
        assert not migration.clean(session.connection())


def test_packs_that_are_not_as_expected_are_left_alone():
    with Session(engine) as session:
        topic = Topic(name="A1.3 Vocab", visibility=TopicVisibility.PUBLIC, word_type=TopicWordType.WORDS)
        session.add(topic)
        session.flush()
        for position in range(1, 101):
            session.add(Concept(id=_FILLER + position, term=f"word {position}", cefr="A1"))
            session.flush()
            session.add(ConceptTopic(concept_id=_FILLER + position, topic_id=topic.id, position=position))
        session.commit()
        before = _pack(session, "A1.3")
        assert not migration.clean(session.connection())
        session.commit()
        assert _pack(session, "A1.3") == before


_PATH_219 = Path(__file__).resolve().parents[1] / "alembic" / "versions" / "219_new_word_fixes.py"
_spec_219 = importlib.util.spec_from_file_location("migration_219", _PATH_219)
migration_219 = importlib.util.module_from_spec(_spec_219)
_spec_219.loader.exec_module(migration_219)


def test_after_218_oclock_becomes_sunset_and_realise_memorise_and_old_translations_go():
    with Session(engine) as session:
        _setup(session)
        assert migration.clean(session.connection())
        session.commit()
        _, oclock, _ = _pack(session, "A1.3")[60]
        assert session.get(Concept, oclock).term == "o'clock"
        _lemma(session, oclock, "valanda")  # made overnight for the wrong word
        session.commit()

        _, realise, _ = _pack(session, "A1.8")[10]
        assert session.get(Concept, realise).term == "realise"

        assert migration_219.fix(session.connection()) == 2
        session.commit()
        session.expire_all()
        word = session.get(Concept, oclock)
        assert (word.term, word.word_type) == ("sunset", "noun")
        assert not session.exec(select(Lemma).where(Lemma.concept_id == oclock)).all()
        assert session.get(Concept, realise).term == "memorise"
        assert len(_pack(session, "A1.3")) == len(_pack(session, "A1.8")) == 100
        assert migration_219.fix(session.connection()) == 0  # once


def test_after_219_no_new_word_is_one_the_packs_had_however_spelled():
    """The 17 words 218 and 219 leave, against the two production had in other spellings."""
    from app.services.concept_service.pack_twins import term_key

    replaced = {old for _, _, old in migration_219.FIXES}
    added = {term_key(term) for term, *_ in migration.NEW_WORDS.values() if term not in replaced}
    added |= {term_key(term) for term, *_ in migration_219.FIXES.values()}
    assert len(added) == 17
    assert not added & {term_key("o’clock"), term_key("realize")}
