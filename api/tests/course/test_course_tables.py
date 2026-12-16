"""The theory card tables: rows round-trip, and deleting a user or a language's progress clears them."""
from datetime import datetime

import pytest
from factories import ensure_lang, learn_in, make_user
from sqlalchemy.exc import IntegrityError
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import (
    Exercise,
    Lesson,
    TheoryCard,
    TheoryQuestion,
    UserCourse,
    UserTheoryCard,
)
from app.services.user_service import (
    delete_all_user_data_keep_account,
    delete_user_account,
    delete_user_lemma_progress_for_language,
)

NOW = datetime(2026, 12, 16, 10, 0, 0)


def _card(session: Session, learning: str, name: str = "present tense", *, content=None) -> TheoryCard:
    card = TheoryCard(
        native_language_code="en", learning_language_code=learning, generation=1, step=1,
        name=name, cefr="A1", scope="regular verbs", example="io parlo",
        catalog_llm_model="test-model", content=content,
    )
    session.add(card)
    session.commit()
    session.refresh(card)
    return card


def _question(session: Session, card: TheoryCard, slug: str, *, retired: bool = False) -> TheoryQuestion:
    question = TheoryQuestion(
        theory_card_id=card.id, slug=slug, type="mcq", kind="theory", prompt="Which?",
        payload={"choices": ["a", "b"], "answer": 0}, llm_model="test-model",
        retired_at=NOW if retired else None,
    )
    session.add(question)
    session.commit()
    session.refresh(question)
    return question


def _progress(session: Session, user_id: int, card: TheoryCard, question: TheoryQuestion) -> None:
    """A deck entry, a pin and one exercise on the card's question."""
    deck = UserTheoryCard(user_id=user_id, theory_card_id=card.id, leitner_bin=2, next_review_at=NOW, practiced_at=NOW)
    lesson = Lesson(user_id=user_id, learning_language=card.learning_language_code, kind="new", start_time=NOW, end_time=NOW)
    session.add(deck)
    session.add(lesson)
    if session.exec(select(UserCourse).where(UserCourse.user_id == user_id)).first() is None:
        session.add(UserCourse(
            user_id=user_id, native_language_code="en",
            learning_language_code=card.learning_language_code, generation=1,
        ))
    session.commit()
    session.refresh(deck)
    session.refresh(lesson)
    session.add(Exercise(
        lesson_id=lesson.id, user_theory_card_id=deck.id, theory_question_id=question.id,
        exercise_type="theory_mcq", result="success", start_time=NOW, end_time=NOW,
    ))
    session.commit()


def _theory_rows(session: Session, user_id: int) -> tuple[int, int, int]:
    lessons = select(Lesson.id).where(Lesson.user_id == user_id)
    return (
        len(session.exec(select(UserTheoryCard).where(UserTheoryCard.user_id == user_id)).all()),
        len(session.exec(select(UserCourse).where(UserCourse.user_id == user_id)).all()),
        len(session.exec(select(Exercise).where(Exercise.lesson_id.in_(lessons))).all()),  # type: ignore[attr-defined]
    )


def test_theory_tables_round_trip(client):
    with Session(engine) as session:
        user = make_user(session)
        ensure_lang(session, "it")
        card = _card(session, "it", content={"title": "x"})
        live = _question(session, card, "q1")
        retired = _question(session, card, "q2", retired=True)
        _progress(session, user.id, card, live)

        assert session.get(TheoryCard, card.id).content == {"title": "x"}
        assert session.get(TheoryQuestion, live.id).retired_at is None
        assert session.get(TheoryQuestion, retired.id).retired_at == NOW
        deck = session.exec(select(UserTheoryCard)).one()
        assert deck.leitner_bin == 2
        assert session.exec(select(UserCourse)).one().generation == 1
        exercise = session.exec(select(Exercise)).one()
        assert (exercise.user_theory_card_id, exercise.theory_question_id) == (deck.id, live.id)
        assert exercise.user_lemma_script_id is None

        with pytest.raises(IntegrityError):
            _card(session, "it")  # same pair, generation and name


def test_delete_account_removes_theory_progress(client):
    with Session(engine) as session:
        ensure_lang(session, "it")
        card = _card(session, "it")
        question = _question(session, card, "q1")
        gone, reset = make_user(session), make_user(session)
        for user in (gone, reset):
            _progress(session, user.id, card, question)
        gone_id, reset_id, card_id, question_id = gone.id, reset.id, card.id, question.id

    with Session(engine) as session:
        delete_user_account(session, gone_id)
    with Session(engine) as session:
        delete_all_user_data_keep_account(session, reset_id)

    with Session(engine) as session:
        assert _theory_rows(session, gone_id) == (0, 0, 0)
        assert _theory_rows(session, reset_id) == (0, 0, 0)
        assert session.exec(select(TheoryCard)).one().id == card_id
        assert session.exec(select(TheoryQuestion)).one().id == question_id


def test_delete_language_progress_removes_theory_cards_of_that_language(client):
    with Session(engine) as session:
        user = make_user(session)
        learn_in(session, user.id, "it")
        ensure_lang(session, "es")
        it_card, es_card = _card(session, "it"), _card(session, "es")
        for card in (it_card, es_card):
            _progress(session, user.id, card, _question(session, card, "q1"))
        session.add(UserCourse(user_id=user.id, native_language_code="en", learning_language_code="es", generation=1))
        session.commit()
        user_id = user.id
        es_id = es_card.id

    with Session(engine) as session:
        delete_user_lemma_progress_for_language(session, user_id, "it")

    with Session(engine) as session:
        decks = session.exec(select(UserTheoryCard).where(UserTheoryCard.user_id == user_id)).all()
        assert [d.theory_card_id for d in decks] == [es_id]
        exercises = session.exec(select(Exercise)).all()
        assert [e.user_theory_card_id for e in exercises] == [decks[0].id]
        assert len(session.exec(select(Lesson).where(Lesson.learning_language == "es")).all()) == 1
        pins = session.exec(select(UserCourse).where(UserCourse.user_id == user_id)).all()
        assert [p.learning_language_code for p in pins] == ["es"]
