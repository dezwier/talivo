"""Users/leaderboard endpoints: list, leaderboard (no auth for read)."""
import uuid
from datetime import datetime, timedelta

from fastapi.testclient import TestClient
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
    Trophy,
    User,
    UserLemmaScript,
)
from app.services.user_service import award_trophies_for_period


def test_get_users_list_returns_200(client: TestClient):
    """GET /api/v1/users/list returns 200 and entries."""
    response = client.get("/api/v1/users/list", params={"page": 1, "page_size": 5})
    assert response.status_code == 200
    data = response.json()
    assert "entries" in data
    assert "total" in data
    assert isinstance(data["entries"], list)


def test_get_users_list_paginates_in_sql(client: TestClient):
    with Session(engine) as session:
        for i in range(3):
            suffix = uuid.uuid4().hex[:8]
            session.add(
                User(
                    username=f"list_page_{suffix}",
                    email=f"list_page_{suffix}@example.com",
                    password=User.hash_password("password123"),
                    lang_native="en",
                    lang_learning="en",
                )
            )
        session.commit()

    first = client.get("/api/v1/users/list", params={"page": 1, "page_size": 1})
    assert first.status_code == 200
    first_data = first.json()
    assert len(first_data["entries"]) == 1
    assert first_data["total"] >= 3
    assert first_data["page_size"] == 1

    second = client.get(
        "/api/v1/users/list",
        params={"offset": 1, "limit": 1},
    )
    assert second.status_code == 200
    second_data = second.json()
    assert len(second_data["entries"]) == 1
    assert second_data["entries"][0]["user"]["id"] != first_data["entries"][0]["user"]["id"]
    assert "email" not in second_data["entries"][0]["user"]
    assert "is_admin" not in second_data["entries"][0]["user"]
    assert "push_cards_due_enabled" not in second_data["entries"][0]["user"]


def test_get_user_by_id_omits_email(client: TestClient, test_user):
    user, _ = test_user
    response = client.get(f"/api/v1/users/{user.id}")
    assert response.status_code == 200
    data = response.json()
    assert data["id"] == user.id
    assert data["username"] == user.username
    assert "email" not in data
    assert "is_admin" not in data


def test_get_leaderboard_learning_words_returns_200(client: TestClient):
    response = client.get(
        "/api/v1/users/leaderboard/learning-words",
        params={"page": 1, "page_size": 5},
    )
    assert response.status_code == 200
    data = response.json()
    assert "entries" in data
    assert isinstance(data["entries"], list)


def test_get_leaderboard_graduated_words_returns_200(client: TestClient):
    response = client.get(
        "/api/v1/users/leaderboard/graduated-words",
        params={"page": 1, "page_size": 5},
    )
    assert response.status_code == 200
    data = response.json()
    assert "entries" in data
    assert isinstance(data["entries"], list)


def _create_user(session: Session, lang_learning: str) -> User:
    suffix = uuid.uuid4().hex[:8]
    user = User(
        username=f"trophy_user_{suffix}",
        email=f"trophy_user_{suffix}@example.com",
        password=User.hash_password("password123"),
        lang_native="en",
        lang_learning=lang_learning,
    )
    session.add(user)
    session.flush()
    return user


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


def _create_uls_with_text(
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


def _create_graduated_words_for_language(
    session: Session,
    user_id: int,
    language_code: str,
    count: int,
    period_start: datetime,
    script_id: int,
) -> None:
    graduated_at = period_start + timedelta(hours=1)
    for i in range(count):
        _create_uls_with_text(
            session,
            user_id=user_id,
            language_code=language_code,
            term=f"w{user_id}_{language_code}_{i}",
            script_id=script_id,
            leitner_bin=8,
            graduated_at=graduated_at,
        )


def test_award_trophies_uses_ranking_language_bucket_not_user_learning_language():
    period_start = datetime(2030, 1, 7, 0, 0, 0)

    with Session(engine) as session:
        it_script = _ensure_default_script(session, "it")
        lt_script = _ensure_default_script(session, "lt")

        # Intentionally mismatch learning language from activity language.
        u1 = _create_user(session, lang_learning="lt")
        u2 = _create_user(session, lang_learning="it")
        u3 = _create_user(session, lang_learning="it")
        u4 = _create_user(session, lang_learning="it")
        u5 = _create_user(session, lang_learning="it")
        u1_id, u2_id, u3_id, u5_id = u1.id, u2.id, u3.id, u5.id

        # Four users compete in Italian; only top 3 should be awarded for "it".
        _create_graduated_words_for_language(session, u1.id, "it", 5, period_start, it_script)
        _create_graduated_words_for_language(session, u2.id, "it", 4, period_start, it_script)
        _create_graduated_words_for_language(session, u3.id, "it", 3, period_start, it_script)
        _create_graduated_words_for_language(session, u4.id, "it", 2, period_start, it_script)

        # Separate Lithuanian bucket winner, despite learning language being Italian.
        _create_graduated_words_for_language(session, u5.id, "lt", 6, period_start, lt_script)
        session.commit()

        award_trophies_for_period(session, "week", period_start)

        write_trophies = session.exec(
            select(Trophy).where(
                Trophy.category == "write",
                Trophy.period_type == "week",
                Trophy.period_start == period_start,
            )
        ).all()
        graduate_trophies = session.exec(
            select(Trophy).where(
                Trophy.category == "graduate",
                Trophy.period_type == "week",
                Trophy.period_start == period_start,
            )
        ).all()

    assert write_trophies == []

    it_trophies = [t for t in graduate_trophies if t.language_code == "it"]
    lt_trophies = [t for t in graduate_trophies if t.language_code == "lt"]

    assert len(it_trophies) == 3
    assert sorted(t.rank for t in it_trophies) == [1, 2, 3]
    assert {t.user_id for t in it_trophies} == {u1_id, u2_id, u3_id}

    # u1 learns Lithuanian but ranked in Italian, so trophy must be Italian.
    assert any(t.user_id == u1_id and t.language_code == "it" for t in it_trophies)
    # u5 learns Italian but ranked in Lithuanian, so trophy must be Lithuanian.
    assert len(lt_trophies) == 1
    assert lt_trophies[0].user_id == u5_id
    assert lt_trophies[0].language_code == "lt"
