"""Users/leaderboard endpoints: list, leaderboard (no auth for read)."""
import uuid
from datetime import datetime, timedelta

from factories import ensure_lang, ensure_script, make_card
from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import (
    Concept,
    Exercise,
    Lemma,
    Lesson,
    TheoryCard,
    Trophy,
    User,
    UserSymbolCard,
    UserTheoryCard,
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
        lang_native="en",
        lang_learning=lang_learning,
    )
    session.add(user)
    session.flush()
    return user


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
        card = make_card(
            session,
            user_id=user_id,
            language_code=language_code,
            term=f"w{user_id}_{language_code}_{i}",
            script_id=script_id,
            leitner_bin=8,
            graduated_at=graduated_at,
        )
        session.get(Concept, session.get(Lemma, card.lemma_id).concept_id).kind = "words"


def test_award_trophies_uses_ranking_language_bucket_not_user_learning_language():
    period_start = datetime(2030, 1, 7, 0, 0, 0)

    with Session(engine) as session:
        it_script = ensure_script(session, "it")
        lt_script = ensure_script(session, "lt")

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


def _practice(session: Session, user_id: int, language: str, when: datetime, **card) -> None:
    """One exercise of a symbol or theory card (``user_symbol_card_id`` / ``user_theory_card_id``)."""
    lesson = Lesson(user_id=user_id, learning_language=language, kind="new", start_time=when, end_time=when)
    session.add(lesson)
    session.flush()
    session.add(Exercise(lesson_id=lesson.id, exercise_type="flashcard", result="success",
                         start_time=when, end_time=when, **card))


def _symbol_cards(session: Session, user_id: int, count: int, when: datetime, *, graduated: bool = False) -> None:
    for i in range(count):
        card = UserSymbolCard(user_id=user_id, language_code="jp", symbol_key=f"hiragana.{user_id}.{int(graduated)}{i}",
                              leitner_bin=8 if graduated else 1, graduated_at=when if graduated else None)
        session.add(card)
        session.flush()
        _practice(session, user_id, "jp", when, user_symbol_card_id=card.id)


def _theory_cards(session: Session, user_id: int, cards: list, when: datetime, *, graduated: bool = False) -> None:
    for theory in cards:
        card = UserTheoryCard(user_id=user_id, theory_card_id=theory.id,
                              leitner_bin=8 if graduated else 1, graduated_at=when if graduated else None)
        session.add(card)
        session.flush()
        _practice(session, user_id, theory.learning_language_code, when, user_theory_card_id=card.id)


def _subject_fixture(session: Session, when: datetime) -> tuple[int, int]:
    """Two learners: ann practiced 3 symbols (2 more graduated) and 1 rule, ben 1 symbol and 2 rules (graduated)."""
    for code in ("en", "jp", "es"):
        ensure_lang(session, code)
    ann, ben = _create_user(session, "jp"), _create_user(session, "es")
    rules = [
        TheoryCard(native_language_code="en", learning_language_code="es", generation=1, step=i, name=f"rule {i}",
                   cefr="A1", scope="s", example="e", catalog_llm_model="test")
        for i in range(2)
    ]
    session.add_all(rules)
    session.flush()
    _symbol_cards(session, ann.id, 3, when)
    _symbol_cards(session, ann.id, 2, when, graduated=True)
    _symbol_cards(session, ben.id, 1, when)
    _theory_cards(session, ann.id, rules[:1], when)
    _theory_cards(session, ben.id, rules, when, graduated=True)
    session.commit()
    return ann.id, ben.id


def test_leaderboards_rank_symbols_and_rules_by_cards(client: TestClient):
    now = datetime.utcnow()
    with Session(engine) as session:
        ann, ben = _subject_fixture(session, now)

    def ranking(kind: str, subject: str, **params) -> list[tuple[int, int]]:
        response = client.get(f"/api/v1/users/leaderboard/{kind}", params={"time_frame": "year", "subject": subject, **params})
        assert response.status_code == 200
        return [(e["user"]["id"], e["count"]) for e in response.json()["entries"]]

    assert ranking("learning-words", "symbols") == [(ann, 5), (ben, 1)]
    assert ranking("graduated-words", "symbols") == [(ann, 2)]
    assert ranking("learning-words", "rules") == [(ben, 2), (ann, 1)]
    assert ranking("graduated-words", "rules") == [(ben, 2)]
    assert ranking("learning-words", "rules", language_codes="jp") == []
    assert ranking("learning-words", "symbols", language_codes="jp") == [(ann, 5), (ben, 1)]
    # Words stay their own ranking: nobody has a word card here.
    assert ranking("learning-words", "words") == []
    assert client.get("/api/v1/users/leaderboard/learning-words", params={"subject": "grammar"}).status_code == 422


def test_award_trophies_per_subject(client: TestClient):
    period_start = datetime(2030, 1, 7, 0, 0, 0)
    with Session(engine) as session:
        ann, ben = _subject_fixture(session, period_start + timedelta(hours=1))
        award_trophies_for_period(session, "week", period_start, send_notifications=False, send_push=False)
        # A second run awards nothing twice.
        award_trophies_for_period(session, "week", period_start, send_notifications=False, send_push=False)
        won = {
            (t.user_id, t.subject, t.category, t.language_code, t.rank)
            for t in session.exec(select(Trophy)).all()
        }
        assert session.get(User, ann).trophy_learn_count == 2
        assert session.get(User, ben).trophy_graduate_count == 1

    assert won == {
        (ann, "symbols", "learn", "jp", 1),
        (ben, "symbols", "learn", "jp", 2),
        (ann, "symbols", "graduate", "jp", 1),
        (ben, "rules", "learn", "es", 1),
        (ann, "rules", "learn", "es", 2),
        (ben, "rules", "graduate", "es", 1),
    }
    subjects = {t["subject"] for t in client.get(f"/api/v1/users/{ann}/trophies").json()["trophies"]}
    assert subjects == {"symbols", "rules"}
