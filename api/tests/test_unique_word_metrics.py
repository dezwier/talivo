"""Unique-word profile stats and period leaderboard metrics."""
from datetime import datetime, timedelta

from factories import ensure_script, make_card
from sqlmodel import Session

from app.core.database import engine
from app.models.models import (
    Concept,
    Exercise,
    Lemma,
    Lesson,
    UserLemmaScript,
)
from app.services.user_service import (
    get_graduated_words_leaderboard_data,
    get_learning_words_leaderboard_data,
)


def _practice(session: Session, uls: UserLemmaScript, language_code: str, when: datetime) -> None:
    lesson = Lesson(
        user_id=uls.user_id,
        learning_language=language_code,
        kind="learned",
        start_time=when,
        end_time=when,
    )
    session.add(lesson)
    session.flush()
    session.add(
        Exercise(
            user_lemma_script_id=uls.id,
            lesson_id=lesson.id,
            exercise_type="test",
            result="success",
            start_time=when,
            end_time=when,
        )
    )


def _make_word_card(session: Session, **card) -> UserLemmaScript:
    """``make_card`` for a word card."""
    uls = make_card(session, **card)
    session.get(Concept, session.get(Lemma, uls.lemma_id).concept_id).kind = "words"
    return uls


def test_summary_learning_vs_graduated_word_bins(client, test_user):
    user, headers = test_user
    with Session(engine) as session:
        script_id = ensure_script(session, "en")
        _make_word_card(
            session,
            user_id=user.id,
            language_code="en",
            term="hello world",
            script_id=script_id,
            leitner_bin=2,
        )
        _make_word_card(
            session,
            user_id=user.id,
            language_code="en",
            term="graduated term",
            script_id=script_id,
            leitner_bin=8,
        )
        session.commit()

    response = client.post(
        "/api/v1/user-lemma-stats/summary",
        headers=headers,
        json={"filter_config": {}},
    )
    assert response.status_code == 200
    rows = {row["language_code"]: row for row in response.json()["language_stats"]}
    assert rows["en"]["unique_learning_words_count"] == 4
    assert rows["en"]["unique_words_count"] == 2
    assert rows["en"]["lemma_count"] == 1
    assert rows["en"]["graduated_count"] == 1


def test_period_learning_words_includes_graduated_cards(client, test_user):
    user, headers = test_user
    start = datetime.utcnow() - timedelta(hours=2)
    practiced_at = datetime.utcnow() - timedelta(hours=1)

    with Session(engine) as session:
        script_id = ensure_script(session, "en")
        learning = _make_word_card(
            session,
            user_id=user.id,
            language_code="en",
            term="only learning",
            script_id=script_id,
            leitner_bin=3,
        )
        graduated = _make_word_card(
            session,
            user_id=user.id,
            language_code="en",
            term="already graduated extra",
            script_id=script_id,
            leitner_bin=8,
            graduated_at=practiced_at,
        )
        _practice(session, learning, "en", practiced_at)
        _practice(session, graduated, "en", practiced_at)
        session.commit()

        results = get_learning_words_leaderboard_data(
            session, start, ["en"], time_frame_end=datetime.utcnow()
        )
        graduated_results = get_graduated_words_leaderboard_data(
            session, start, ["en"], time_frame_end=datetime.utcnow()
        )

    learning_by_user = {uid: count for uid, count in results}
    assert learning_by_user[user.id] == 5  # learning ∪ graduated terms
    graduated_by_user = {uid: count for uid, count in graduated_results}
    assert graduated_by_user[user.id] == 3  # "already" + "graduated" + "extra"

    response = client.get(
        "/api/v1/users/leaderboard/learning-words",
        params={"time_frame": "year", "page": 1, "page_size": 10},
    )
    assert response.status_code == 200
    entries = response.json()["entries"]
    match = next(e for e in entries if e["user"]["id"] == user.id)
    assert match["count"] == 5
