from __future__ import annotations

from datetime import datetime, timedelta

from sqlmodel import Session

from app.core.database import engine
from app.models.models import (
    GrammarArticle,
    GrammarCatalog,
    Language,
    Lesson,
    UserGrammarReadEvent,
)


def _seed_grammar_article(session: Session, *, language_code: str) -> int:
    if session.get(Language, language_code) is None:
        session.add(Language(code=language_code, name=f"Language {language_code}"))
        session.flush()
    catalog = GrammarCatalog(
        language_code=language_code,
        name=f"g.test.{language_code}",
        description="d",
        example="e",
        cefr="A1",
        step=1,
    )
    session.add(catalog)
    session.flush()
    article = GrammarArticle(
        grammar_catalog_id=int(catalog.id),
        language_code=language_code,
        title="T",
        description="D",
        text="body",
    )
    session.add(article)
    session.flush()
    return int(article.id)


def test_exercises_daily_merges_lessons_and_article_events_and_keeps_card_kind(
    client,
    test_user: tuple,
):
    user, headers = test_user
    now = datetime.utcnow()

    with Session(engine) as session:
        article_id = _seed_grammar_article(session, language_code="en")
        # Card/single lesson kind must stay included in daily totals.
        session.add(
            Lesson(
                user_id=user.id,
                learning_language="en",
                kind="drawer_single",
                start_time=now - timedelta(minutes=25),
                end_time=now - timedelta(minutes=5),
            )
        )
        # Regular lesson contributes to same day/lang total.
        session.add(
            Lesson(
                user_id=user.id,
                learning_language="en",
                kind="new",
                start_time=now - timedelta(minutes=65),
                end_time=now - timedelta(minutes=55),
            )
        )
        # Foreground article reading duration contributes as well.
        session.add(
            UserGrammarReadEvent(
                user_id=user.id,
                grammar_article_id=article_id,
                learning_language="en",
                started_at=now - timedelta(minutes=50),
                ended_at=now - timedelta(minutes=45),
                duration_seconds=300,
            )
        )
        session.commit()

    response = client.post(
        "/api/v1/user-lemma-stats/exercises-daily",
        headers=headers,
        json={
            "filter_config": {},
            "metric_type": "time",
            "days_back": 365,
        },
    )
    assert response.status_code == 200
    payload = response.json()

    en_row = next(item for item in payload["language_data"] if item["language_code"] == "en")
    today = now.date().isoformat()
    today_row = next(item for item in en_row["daily_data"] if item["date"] == today)

    # 20 + 10 + 5 = 35 minutes
    assert today_row["count"] == 35


def test_exercises_daily_applies_language_and_days_back_filters(client, test_user: tuple):
    user, headers = test_user
    now = datetime.utcnow()
    yesterday = now - timedelta(days=1)

    with Session(engine) as session:
        article_id = _seed_grammar_article(session, language_code="es")
        session.add(
            Lesson(
                user_id=user.id,
                learning_language="en",
                kind="new",
                start_time=yesterday - timedelta(minutes=20),
                end_time=yesterday - timedelta(minutes=10),
            )
        )
        session.add(
            UserGrammarReadEvent(
                user_id=user.id,
                grammar_article_id=article_id,
                learning_language="es",
                started_at=now - timedelta(minutes=12),
                ended_at=now - timedelta(minutes=2),
                duration_seconds=600,
            )
        )
        session.commit()

    response = client.post(
        "/api/v1/user-lemma-stats/exercises-daily",
        headers=headers,
        json={
            "filter_config": {"visible_languages": "es"},
            "metric_type": "time",
            "days_back": 0,
        },
    )
    assert response.status_code == 200
    payload = response.json()

    assert len(payload["language_data"]) == 1
    assert payload["language_data"][0]["language_code"] == "es"
    assert len(payload["language_data"][0]["daily_data"]) == 1
