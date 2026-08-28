"""Unique-word profile stats and period leaderboard metrics."""
from datetime import datetime, timedelta

from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import (
    Concept,
    Exercise,
    Language,
    LanguageScript,
    Lemma,
    LemmaScript,
    Lesson,
    Script,
    UserLemmaScript,
)
from app.services.user_service import (
    get_graduated_words_leaderboard_data,
    get_learning_words_leaderboard_data,
)
from app.utils.text_utils import unique_words_from_term


def test_unique_words_from_term_splits_phrases_and_apostrophes():
    assert unique_words_from_term("Hello World") == {"hello", "world"}
    assert unique_words_from_term("l'eau froide") == {"l", "eau", "froide"}
    assert unique_words_from_term("  ") == set()
    assert unique_words_from_term(None) == set()
    assert unique_words_from_term("Hello hello") == {"hello"}


def _ensure_default_script(session: Session, language_code: str) -> int:
    if session.get(Language, language_code) is None:
        session.add(Language(code=language_code, name=language_code.upper()))
        session.flush()
    latin = session.exec(select(Script).where(Script.code == "latin")).first()
    if latin is None:
        latin = Script(code="latin", name="Latin", type="alphabet")
        session.add(latin)
        session.flush()
    if session.get(LanguageScript, (language_code, latin.id)) is None:
        session.add(
            LanguageScript(
                language_code=language_code,
                script_id=latin.id,
                is_default=True,
                learning_order=1,
            )
        )
        session.flush()
    return int(latin.id)


def _create_uls(
    session: Session,
    *,
    user_id: int,
    language_code: str,
    term: str,
    script_id: int,
    leitner_bin: int,
    graduated_at: datetime | None = None,
) -> UserLemmaScript:
    concept = Concept(user_id=user_id, term=term)
    session.add(concept)
    session.flush()
    lemma = Lemma(
        concept_id=concept.id,
        language_code=language_code,
        status="active",
        source="test",
    )
    session.add(lemma)
    session.flush()
    session.add(LemmaScript(lemma_id=lemma.id, script_id=script_id, text=term))
    uls = UserLemmaScript(
        user_id=user_id,
        lemma_id=lemma.id,
        script_id=script_id,
        leitner_bin=leitner_bin,
        graduated_at=graduated_at,
    )
    session.add(uls)
    session.flush()
    return uls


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


def test_summary_learning_vs_graduated_word_bins(client, test_user):
    user, headers = test_user
    with Session(engine) as session:
        script_id = _ensure_default_script(session, "en")
        _create_uls(
            session,
            user_id=user.id,
            language_code="en",
            term="hello world",
            script_id=script_id,
            leitner_bin=2,
        )
        _create_uls(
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
        script_id = _ensure_default_script(session, "en")
        learning = _create_uls(
            session,
            user_id=user.id,
            language_code="en",
            term="only learning",
            script_id=script_id,
            leitner_bin=3,
        )
        graduated = _create_uls(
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
