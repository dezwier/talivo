"""One Leitner rule for word cards and theory cards, with the platform config defaults."""
from datetime import datetime, timedelta
from types import SimpleNamespace

from factories import ensure_lang, make_user
from sqlmodel import Session

from app.core.database import engine
from app.models.models import Exercise, Lesson, TheoryCard, UserTheoryCard
from app.services.platform_config import (
    get_leitner_graduation_bin,
    get_leitner_review_interval_hours_for_bin,
)
from app.services.srs_service import apply_leitner, update_srs_for_theory_card

T0 = datetime(2026, 12, 16, 10, 0, 0)


def _progress(bin_: int = 0, next_review_at=None, graduated_at=None):
    return SimpleNamespace(
        leitner_bin=bin_, last_review_time=None,
        next_review_at=next_review_at, graduated_at=graduated_at,
    )


def _due(bin_: int):
    return _progress(bin_, next_review_at=T0 - timedelta(hours=1))


def _hours(bin_: int) -> timedelta:
    return timedelta(hours=get_leitner_review_interval_hours_for_bin(bin_))


def test_new_theory_card_goes_to_bin_1():
    progress = _progress()
    apply_leitner(progress, ["fail", "success"], T0, is_new=True)
    assert progress.leitner_bin == 1
    assert progress.last_review_time == T0
    assert progress.next_review_at == T0 + _hours(1)


def test_success_moves_up_and_sets_interval():
    progress = _due(2)
    apply_leitner(progress, ["success", "success"], T0, is_new=False)
    assert progress.leitner_bin == 3
    assert progress.last_review_time == T0
    assert progress.next_review_at == T0 + _hours(3)


def test_fail_drops_two_bins_not_below_1():
    progress = _due(5)
    apply_leitner(progress, ["success", "fail"], T0, is_new=False)
    assert progress.leitner_bin == 3
    progress = _due(2)
    apply_leitner(progress, ["fail"], T0, is_new=False)
    assert progress.leitner_bin == 1
    assert progress.next_review_at == T0 + _hours(1)


def test_hint_keeps_bin():
    progress = _due(4)
    apply_leitner(progress, ["success", "hint"], T0, is_new=False)
    assert progress.leitner_bin == 4
    assert progress.next_review_at == T0 + _hours(4)


def test_early_review_changes_nothing():
    progress = _progress(3, next_review_at=T0 + timedelta(hours=5))
    apply_leitner(progress, ["success"], T0, is_new=False)
    assert progress.leitner_bin == 3
    assert progress.last_review_time is None
    assert progress.next_review_at == T0 + timedelta(hours=5)


def test_graduation_sets_graduated_at_once():
    graduation = get_leitner_graduation_bin()
    progress = _due(graduation - 1)
    apply_leitner(progress, ["success"], T0, is_new=False)
    assert progress.leitner_bin == graduation
    assert progress.graduated_at == T0
    later = T0 + timedelta(days=400)
    progress.next_review_at = T0
    apply_leitner(progress, ["success"], later, is_new=False)
    assert progress.leitner_bin == graduation + 1
    assert progress.graduated_at == T0


def _deck_card(session: Session) -> UserTheoryCard:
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
    session.commit()
    session.refresh(deck)
    return deck


def _lesson(session: Session, deck: UserTheoryCard, results: list[str], at: datetime):
    lesson = Lesson(
        user_id=deck.user_id, learning_language="it", kind="new", start_time=at, end_time=at,
    )
    session.add(lesson)
    session.commit()
    session.refresh(lesson)
    rows = [
        Exercise(
            lesson_id=lesson.id, user_theory_card_id=deck.id, exercise_type="theory_mcq",
            result=result, start_time=at, end_time=at + timedelta(seconds=i),
        )
        for i, result in enumerate(results)
    ]
    session.add_all(rows)
    session.commit()
    return lesson.id, rows


def test_update_srs_for_theory_card_new_then_review():
    with Session(engine) as session:
        deck = _deck_card(session)
        lesson_id, rows = _lesson(session, deck, ["success", "fail"], T0)
        update_srs_for_theory_card(session, deck, lesson_id, rows)
        assert deck.leitner_bin == 1
        assert deck.next_review_at == T0 + timedelta(seconds=1) + _hours(1)

        later = deck.next_review_at + timedelta(hours=1)
        lesson_id, rows = _lesson(session, deck, ["success"], later)
        update_srs_for_theory_card(session, deck, lesson_id, rows)
        assert deck.leitner_bin == 2


def test_discovery_of_a_card_in_the_deck_is_no_leitner_result():
    with Session(engine) as session:
        deck = _deck_card(session)
        lesson_id, rows = _lesson(session, deck, ["success"], T0)
        update_srs_for_theory_card(session, deck, lesson_id, rows)
        assert deck.leitner_bin == 1
        later = deck.next_review_at + timedelta(hours=1)
        lesson_id, rows = _lesson(session, deck, ["fail", "success"], later)
        rows[0].exercise_type = "theory_discovery"  # the rule seen again, then an answer
        update_srs_for_theory_card(session, deck, lesson_id, rows)
        assert deck.leitner_bin == 2
        before = (deck.leitner_bin, deck.next_review_at, deck.last_review_time)
        lesson_id, rows = _lesson(session, deck, ["fail"], deck.next_review_at + timedelta(hours=1))
        rows[0].exercise_type = "theory_discovery"  # only seen again: the bin stays
        update_srs_for_theory_card(session, deck, lesson_id, rows)
        assert (deck.leitner_bin, deck.next_review_at, deck.last_review_time) == before
