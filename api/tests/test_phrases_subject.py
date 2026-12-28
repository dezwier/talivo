"""Phrases as a subject of its own: sentence cards are ranked, awarded and counted apart from words."""
from datetime import datetime, timedelta

import pytest
from factories import ensure_script, make_card, make_user
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import Concept, Exercise, Lemma, LemmaScript, Lesson, Trophy, User, UserLemmaScript
from app.services.notification_service import push
from app.services.user_service import (
    award_trophies_for_period,
    get_graduated_leaderboard_data,
    get_graduated_leaderboard_data_by_language,
    get_learning_leaderboard_data,
    get_learning_leaderboard_data_by_language,
)


def _card(session: Session, user_id: int, term: str, kind: str, when: datetime, *,
          graduated: bool = False) -> UserLemmaScript:
    """A card of this kind, practiced once at ``when``."""
    card = make_card(session, user_id=user_id, term=term, leitner_bin=8 if graduated else 2,
                     graduated_at=when if graduated else None)
    lemma = session.get(Lemma, card.lemma_id)
    session.get(Concept, lemma.concept_id).kind = kind
    _practice(session, card, when)
    return card


def _practice(session: Session, card: UserLemmaScript, when: datetime) -> None:
    lesson = Lesson(user_id=card.user_id, learning_language="en", kind="learned", start_time=when, end_time=when)
    session.add(lesson)
    session.flush()
    session.add(Exercise(user_lemma_script_id=card.id, lesson_id=lesson.id, exercise_type="test",
                         result="success", start_time=when, end_time=when))


def _second_script(session: Session, card: UserLemmaScript, script_id: int, when: datetime, **progress) -> None:
    """The same card practiced in a second script."""
    session.add(LemmaScript(lemma_id=card.lemma_id, script_id=script_id, text="other script"))
    second = UserLemmaScript(user_id=card.user_id, lemma_id=card.lemma_id, script_id=script_id, **progress)
    session.add(second)
    session.flush()
    _practice(session, second, when)


def _word_and_sentence(session: Session, when: datetime) -> int:
    """A user with the word card "dog" and the sentence card "the dog runs", both graduated;
    the sentence is practiced in two scripts."""
    ensure_script(session, "en", script_id=1)
    other = ensure_script(session, "en", script_id=2, code="phrases_other", is_default=False, learning_order=2)
    user = make_user(session)
    _card(session, user.id, "dog", "words", when, graduated=True)
    sentence = _card(session, user.id, "the dog runs", "sentences", when, graduated=True)
    _second_script(session, sentence, other, when, leitner_bin=8, graduated_at=when)
    session.commit()
    return user.id


def _counts(subject: str, when: datetime) -> tuple[list, list, list, list]:
    start, end = when - timedelta(hours=1), when + timedelta(hours=1)
    with Session(engine) as session:
        return (
            get_learning_leaderboard_data(session, subject, start, None, time_frame_end=end),
            get_graduated_leaderboard_data(session, subject, start, None, time_frame_end=end),
            get_learning_leaderboard_data_by_language(session, subject, start, end),
            get_graduated_leaderboard_data_by_language(session, subject, start, end),
        )


def test_words_ranking_ignores_sentence_cards():
    when = datetime(2031, 3, 5, 12)
    with Session(engine) as session:
        user_id = _word_and_sentence(session, when)

    assert _counts("words", when) == (
        [(user_id, 1)], [(user_id, 1)], [(user_id, "en", 1)], [(user_id, "en", 1)],
    )


def test_phrases_ranking_counts_cards():
    when = datetime(2031, 4, 9, 12)
    with Session(engine) as session:
        user_id = _word_and_sentence(session, when)

    assert _counts("phrases", when) == (
        [(user_id, 1)], [(user_id, 1)], [(user_id, "en", 1)], [(user_id, "en", 1)],
    )


@pytest.mark.parametrize("fetch", [get_learning_leaderboard_data, get_graduated_leaderboard_data])
@pytest.mark.parametrize("start", [datetime(2031, 1, 1), None])
def test_unknown_subject_is_an_error(fetch, start):
    with Session(engine) as session, pytest.raises(ValueError):
        fetch(session, "bogus", start, None)


@pytest.mark.parametrize("fetch", [
    get_learning_leaderboard_data_by_language, get_graduated_leaderboard_data_by_language,
])
def test_unknown_subject_is_an_error_by_language(fetch):
    with Session(engine) as session, pytest.raises(ValueError):
        fetch(session, "bogus", datetime(2031, 1, 1), datetime(2031, 2, 1))


def test_phrases_trophy_is_awarded(monkeypatch):
    period_start = datetime(2031, 5, 5)
    bodies: list[str] = []
    monkeypatch.setattr(push.device_tokens, "for_user", lambda session, user_id: ["token"])
    monkeypatch.setattr(push.device_tokens, "notify", lambda session, user_id, **kw: bodies.append(kw["body"]))

    with Session(engine) as session:
        user_id = _word_and_sentence(session, period_start + timedelta(hours=1))
        user = session.get(User, user_id)
        user.push_trophy_enabled = True
        session.commit()

        award_trophies_for_period(session, "week", period_start, send_notifications=False)

        won = {
            (t.subject, t.category, t.rank)
            for t in session.exec(select(Trophy).where(Trophy.user_id == user_id)).all()
        }

    assert {("phrases", "learn", 1), ("phrases", "graduate", 1)} <= won
    assert "You earned a trophy! (Learn phrases, Week)" in bodies
    assert "You earned a trophy! (Graduate phrases, Week)" in bodies


def test_words_trophy_won_with_sentence_cards_stays():
    period_start = datetime(2031, 6, 2)
    when = period_start + timedelta(hours=1)
    with Session(engine) as session:
        ensure_script(session, "en", script_id=1)
        phrases_only, word_learner = make_user(session), make_user(session)
        _card(session, phrases_only.id, "the dog runs", "sentences", when, graduated=True)
        # Someone else has word cards, so words trophies are awarded in this very bucket.
        _card(session, word_learner.id, "dog", "words", when, graduated=True)
        # Won when sentences still counted as words.
        old = Trophy(user_id=phrases_only.id, subject="words", category="learn", period_type="week",
                     period_start=period_start, rank=2, language_code="en")
        session.add(old)
        phrases_only.trophy_learn_count = 1
        session.commit()
        session.refresh(old)
        before = old.model_dump()
        user_id, other_id = phrases_only.id, word_learner.id

        award_trophies_for_period(session, "week", period_start, send_notifications=False, send_push=False)

    with Session(engine) as session:
        words = session.exec(select(Trophy).where(Trophy.subject == "words", Trophy.period_start == period_start)).all()
        assert [t.model_dump() for t in words if t.user_id == user_id] == [before]
        assert {(t.user_id, t.category) for t in words if t.user_id != user_id} == {
            (other_id, "learn"), (other_id, "graduate")}
        # The old one, and the phrases one won now.
        assert session.get(User, user_id).trophy_learn_count == 2


def test_summary_has_phrases_counts(client, test_user):
    user, headers = test_user
    with Session(engine) as session:
        ensure_script(session, "en", script_id=1)
        other = ensure_script(session, "en", script_id=2, code="phrases_other", is_default=False, learning_order=2)
        when = datetime.utcnow()
        _card(session, user.id, "dog", "words", when)
        sentence = _card(session, user.id, "the dog runs", "sentences", when, graduated=True)
        _second_script(session, sentence, other, when, leitner_bin=2)
        _card(session, user.id, "a cat sleeps", "sentences", when)
        make_card(session, user_id=user.id, term="not started yet", leitner_bin=0)
        session.commit()

    for card_kinds in (None, "words"):
        response = client.post(
            "/api/v1/user-lemma-stats/summary", headers=headers,
            json={"filter_config": {"card_kinds": card_kinds} if card_kinds else {}},
        )
        assert response.status_code == 200
        row = {r["language_code"]: r for r in response.json()["language_stats"]}["en"]
        # Phrases are counted whatever kinds the request asks the word fields for.
        assert (row["phrases_learning_count"], row["phrases_graduated_count"]) == (2, 1)
        # The word fields follow the request: without card_kinds, sentences are in them.
        assert row["unique_learning_words_count"] == (1 if card_kinds else 6)


def test_public_summary_leaves_sentence_cards_out_of_words(client, test_user):
    """Another user's Words counts follow ``card_kinds``, as their Phrases counts are apart."""
    user, _ = test_user
    with Session(engine) as session:
        ensure_script(session, "en", script_id=1)
        when = datetime.utcnow()
        _card(session, user.id, "dog", "words", when, graduated=True)
        _card(session, user.id, "the cat sleeps", "sentences", when, graduated=True)
        session.commit()

    response = client.post(
        f"/api/v1/user-lemma-stats/public/{user.id}/summary", json={"filter_config": {"card_kinds": "words"}},
    )
    assert response.status_code == 200
    row = {r["language_code"]: r for r in response.json()["language_stats"]}["en"]
    assert (row["unique_words_count"], row["graduated_count"]) == (1, 1)
    assert row["phrases_graduated_count"] == 1
