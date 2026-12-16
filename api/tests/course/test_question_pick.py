"""Which question of a theory card's bank goes on the back."""
import random
from datetime import datetime, timedelta

from factories import ensure_lang, make_user
from sqlmodel import Session

from app.core.database import engine
from app.models.models import Exercise, Lesson, TheoryCard, TheoryQuestion, UserTheoryCard
from app.services.course_service.question_pick import AnswerStat, answer_stats, pick_question

T0 = datetime(2026, 12, 16, 10, 0, 0)


def _q(id_: int, kind: str = "theory", retired: bool = False) -> TheoryQuestion:
    return TheoryQuestion(
        id=id_, theory_card_id=1, slug=f"q{id_}", type="mcq", kind=kind, prompt="p",
        llm_model="m", retired_at=T0 if retired else None,
    )


def _stat(id_: int, minutes: int, ok: bool) -> AnswerStat:
    return AnswerStat(id_, T0 + timedelta(minutes=minutes), ok)


def _pick(questions, stats=None, bin_=1, last=None, seed=0):
    return pick_question(
        questions, stats or {}, leitner_bin=bin_, last_question_id=last, rng=random.Random(seed),
    )


def test_retired_never_picked():
    questions = [_q(1, retired=True), _q(2, retired=True), _q(3)]
    for seed in range(10):
        assert _pick(questions, seed=seed).id == 3
    assert _pick([_q(1, retired=True)]) is None


def test_unseen_before_seen():
    questions = [_q(1), _q(2), _q(3), _q(4)]
    stats = {1: _stat(1, 0, True), 2: _stat(2, 1, False)}
    picks = {_pick(questions, stats, seed=s).id for s in range(30)}
    assert picks == {3, 4}
    assert _pick(questions, stats, seed=0).id == _pick(questions, stats, seed=0).id


def test_failed_before_succeeded_then_oldest():
    questions = [_q(1), _q(2), _q(3)]
    stats = {1: _stat(1, 0, True), 2: _stat(2, 5, False), 3: _stat(3, 3, False)}
    assert _pick(questions, stats).id == 3  # failed, oldest answer first
    stats = {1: _stat(1, 9, True), 2: _stat(2, 2, True), 3: _stat(3, 5, True)}
    assert _pick(questions, stats).id == 2  # all succeeded: oldest answered


def test_kind_follows_bin():
    questions = [_q(1, "theory"), _q(2, "practice")]
    assert _pick(questions, bin_=2).id == 1
    assert _pick(questions, bin_=3).id == 2
    only_theory = [_q(1, "theory"), _q(3, "theory")]
    assert _pick(only_theory, bin_=5).kind == "theory"
    only_practice = [_q(2, "practice")]
    assert _pick(only_practice, bin_=1).id == 2


def test_not_twice_in_a_row():
    questions = [_q(1), _q(2)]
    for seed in range(10):
        assert _pick(questions, last=1, seed=seed).id == 2
    assert _pick([_q(1)], last=1).id == 1


def test_no_questions_returns_none():
    assert _pick([]) is None


def test_answer_stats_latest_per_question_and_overall_last():
    with Session(engine) as session:
        user = make_user(session)
        ensure_lang(session, "en")
        ensure_lang(session, "it")
        card = TheoryCard(
            native_language_code="en", learning_language_code="it", generation=1, step=1,
            name="present tense", cefr="A1", scope="regular verbs", example="io parlo",
            catalog_llm_model="test-model",
        )
        session.add(card)
        session.commit()
        deck = UserTheoryCard(user_id=user.id, theory_card_id=card.id)
        session.add(deck)
        questions = [
            TheoryQuestion(
                theory_card_id=card.id, slug=f"q{i}", type="mcq", kind="theory", prompt="p",
                llm_model="m",
            )
            for i in range(2)
        ]
        session.add_all(questions)
        lesson = Lesson(
            user_id=user.id, learning_language="it", kind="new", start_time=T0, end_time=T0,
        )
        session.add(lesson)
        session.commit()
        q1, q2 = questions

        def ex(question, result, minutes):
            return Exercise(
                lesson_id=lesson.id, user_theory_card_id=deck.id, theory_question_id=question.id,
                exercise_type="theory_mcq", result=result, start_time=T0,
                end_time=T0 + timedelta(minutes=minutes),
            )

        session.add_all([
            ex(q1, "fail", 1), ex(q1, "success", 2), ex(q2, "hint", 3), ex(q2, "fail", 4),
            ex(q1, "success", 4),  # same end as q2's fail, higher id: overall latest
        ])
        session.commit()

        stats, last = answer_stats(session, deck.id)
        assert last == q1.id
        assert stats[q1.id] == AnswerStat(q1.id, T0 + timedelta(minutes=4), True)
        assert stats[q2.id] == AnswerStat(q2.id, T0 + timedelta(minutes=4), False)

        assert answer_stats(session, 999_999) == ({}, None)
