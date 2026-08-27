"""
Snapshot regression tests for user_lemma_stats aggregations.

Locks down the response shape returned by `GET /api/v1/user-lemma-stats/...`
endpoints so that the planned thinning of `endpoints/user_lemma_stats.py`
(Phase 7) cannot silently change the wire format consumed by the Flutter app.
"""
from __future__ import annotations

from sqlmodel import Session

from sqlmodel import select

from app.core.database import engine
from app.models.models import (
    Concept,
    Language,
    Lemma,
    Script,
    UserLemmaScript,
)


def _ensure_latin_script(session: Session) -> int:
    latin = session.exec(select(Script).where(Script.code == "latin")).first()
    if latin is None:
        latin = Script(code="latin", name="Latin", type="alphabet")
        session.add(latin)
        session.commit()
        session.refresh(latin)
    return int(latin.id)


def test_language_activity_shape_empty(client, auth_headers):
    """Fresh user: counts is an empty dict; the top-level key is always present."""
    response = client.get(
        "/api/v1/user-lemma-stats/language-activity",
        headers=auth_headers,
    )
    assert response.status_code == 200
    payload = response.json()
    assert set(payload.keys()) == {"counts"}
    assert payload["counts"] == {}


def test_language_activity_shape_with_data(client, test_user):
    user, headers = test_user

    with Session(engine) as session:
        for code in ("nl", "fr"):
            if session.get(Language, code) is None:
                session.add(Language(code=code, name=code.upper()))
        session.commit()
        latin_id = _ensure_latin_script(session)

        for code, n_practiced in (("nl", 3), ("fr", 1)):
            for _ in range(n_practiced):
                concept = Concept(user_id=user.id, term=f"t-{code}")
                session.add(concept)
                session.flush()
                lemma = Lemma(
                    concept_id=concept.id,
                    language_code=code,
                    entry_kind="word",
                    status="active",
                    source="test",
                )
                session.add(lemma)
                session.flush()
                session.add(
                    UserLemmaScript(
                        user_id=user.id,
                        lemma_id=lemma.id,
                        script_id=latin_id,
                        leitner_bin=2,
                    )
                )
        session.commit()

    response = client.get(
        "/api/v1/user-lemma-stats/language-activity",
        headers=headers,
    )
    assert response.status_code == 200
    payload = response.json()
    assert set(payload.keys()) == {"counts"}
    assert payload["counts"] == {"nl": 3, "fr": 1}


# Top-level/per-row key sets locked down for Phase 7 (endpoint thinning).
_SUMMARY_TOP_KEYS = {"language_stats"}
_SUMMARY_ROW_REQUIRED_KEYS = {
    "language_code",
    "lemma_count",
    "exercise_count",
    "lesson_count",
    "unique_words_count",
    "unique_learning_words_count",
    "cards_made",
    "graduated_count",
}


def test_summary_stats_shape(client, test_user):
    """POST /summary returns the documented language_stats array shape."""
    _, headers = test_user
    response = client.post(
        "/api/v1/user-lemma-stats/summary",
        headers=headers,
        json={"filter_config": {}},
    )
    assert response.status_code == 200
    payload = response.json()
    assert set(payload.keys()) == _SUMMARY_TOP_KEYS
    assert isinstance(payload["language_stats"], list)
    for row in payload["language_stats"]:
        missing = _SUMMARY_ROW_REQUIRED_KEYS - row.keys()
        assert not missing, f"missing language_stat keys: {missing}"


def test_summary_stats_public_and_auth_share_row_shape(client, test_user):
    """Public + auth summary endpoints expose identical per-row keys.

    They differ in ``cards_made`` semantics and which languages are surfaced
    (see :class:`CardsMadeStrategy`), but every present row must always carry
    the same key set; the wire contract is shared.
    """
    user, headers = test_user

    auth = client.post(
        "/api/v1/user-lemma-stats/summary",
        headers=headers,
        json={"filter_config": {}},
    )
    assert auth.status_code == 200

    public = client.post(
        f"/api/v1/user-lemma-stats/public/{user.id}/summary",
        json={"filter_config": {}},
    )
    assert public.status_code == 200

    assert set(auth.json().keys()) == set(public.json().keys()) == _SUMMARY_TOP_KEYS
    for row in auth.json()["language_stats"] + public.json()["language_stats"]:
        missing = _SUMMARY_ROW_REQUIRED_KEYS - row.keys()
        assert not missing, f"missing language_stat keys: {missing}"


_LEITNER_TOP_KEYS = {
    "language_code",
    "distribution",
    "new_concepts_count",
    "first_next_review_at",
    "graduation_bin",
    "review_intervals_hours",
    "review_interval_bin_8_plus_hours",
}
_LEITNER_BIN_REQUIRED_KEYS = {"bin", "count", "count_due", "count_not_due"}


def test_leitner_distribution_shape(client, test_user):
    """POST /leitner-distribution returns the documented distribution shape."""
    _, headers = test_user
    response = client.post(
        "/api/v1/user-lemma-stats/leitner-distribution",
        headers=headers,
        json={"language_code": "en", "filter_config": {}},
    )
    assert response.status_code == 200
    payload = response.json()
    missing = _LEITNER_TOP_KEYS - payload.keys()
    assert not missing, f"missing leitner top-level keys: {missing}"
    assert isinstance(payload["distribution"], list)
    for row in payload["distribution"]:
        bin_missing = _LEITNER_BIN_REQUIRED_KEYS - row.keys()
        assert not bin_missing, f"missing leitner bin keys: {bin_missing}"


_PRACTICE_DAILY_TOP_KEYS = {"language_data"}
_PRACTICE_LANGUAGE_REQUIRED_KEYS = {"language_code", "daily_data"}
_PRACTICE_DAILY_REQUIRED_KEYS = {"date", "count"}


def test_exercises_daily_shape(client, test_user):
    """POST /exercises-daily returns the documented per-language daily shape."""
    _, headers = test_user
    response = client.post(
        "/api/v1/user-lemma-stats/exercises-daily",
        headers=headers,
        json={"days_back": 7, "filter_config": {}},
    )
    assert response.status_code == 200
    payload = response.json()
    assert set(payload.keys()) == _PRACTICE_DAILY_TOP_KEYS
    assert isinstance(payload["language_data"], list)
    for lang in payload["language_data"]:
        lang_missing = _PRACTICE_LANGUAGE_REQUIRED_KEYS - lang.keys()
        assert not lang_missing, f"missing per-language keys: {lang_missing}"
        assert isinstance(lang["daily_data"], list)
        for daily in lang["daily_data"]:
            daily_missing = _PRACTICE_DAILY_REQUIRED_KEYS - daily.keys()
            assert not daily_missing, f"missing daily keys: {daily_missing}"
