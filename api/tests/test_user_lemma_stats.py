from __future__ import annotations

from datetime import datetime, timedelta

from conftest import _create_user
from sqlmodel import Session

from app.core.database import engine
from app.core.security import create_access_token
from app.models.enums import TopicShareStatus, TopicVisibility
from app.models.models import (
    Concept,
    ConceptTopic,
    GrammarCatalog,
    Language,
    LanguageScript,
    Lemma,
    LemmaScript,
    Lesson,
    Script,
    Topic,
    UserGrammar,
    UserGrammarReadEvent,
    UserTopic,
)
from app.services.user_grammar_service import reconcile_grammar_read_events


def _seed_grammar_article(session: Session, *, language_code: str) -> int:
    if session.get(Language, language_code) is None:
        session.add(Language(code=language_code, name=f"Language {language_code}"))
        session.flush()
    catalog = GrammarCatalog(
        native_language_code="en",
        learning_language_code=language_code,
        name=f"g.test.{language_code}",
        description="d",
        example="e",
        cefr="A1",
        step=1,
        title="T",
        article_description="D",
        text="body",
    )
    session.add(catalog)
    session.commit()
    session.refresh(catalog)
    return int(catalog.id)


def test_exercises_daily_merges_lessons_and_article_events_and_keeps_card_kind(
    client,
    test_user: tuple,
):
    user, headers = test_user
    # Noon: events minutes before "now" stay on the same day whenever the test runs.
    now = datetime.utcnow().replace(hour=12, minute=0, second=0, microsecond=0)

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
                grammar_catalog_id=article_id,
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
    # Noon: events minutes before "now" stay on the same day whenever the test runs.
    now = datetime.utcnow().replace(hour=12, minute=0, second=0, microsecond=0)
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
                grammar_catalog_id=article_id,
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


def test_reconcile_grammar_read_events_is_idempotent_and_feeds_calendar(
    client, test_user: tuple
):
    user, headers = test_user
    # Noon: events minutes before "now" stay on the same day whenever the test runs.
    now = datetime.utcnow().replace(hour=12, minute=0, second=0, microsecond=0)

    with Session(engine) as session:
        article_id = _seed_grammar_article(session, language_code="en")
        session.add(
            UserGrammar(
                user_id=user.id,
                grammar_catalog_id=article_id,
                is_favorite=False,
                total_read_seconds=120,
                session_started_at=None,
                created_at=now,
                updated_at=now,
            )
        )
        session.commit()
        first = reconcile_grammar_read_events(session)
        session.commit()
        second = reconcile_grammar_read_events(session)
        session.commit()

    assert first == 1
    assert second == 0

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
    assert today_row["count"] == 2


def test_leitner_distribution_includes_shared_private_topic_for_receiver(client, test_user: tuple):
    receiver, _headers = test_user
    # Noon: events minutes before "now" stay on the same day whenever the test runs.
    now = datetime.utcnow().replace(hour=12, minute=0, second=0, microsecond=0)

    with Session(engine) as session:
        if session.get(Language, "en") is None:
            session.add(Language(code="en", name="English"))
            session.commit()
        if session.get(Script, 1) is None:
            session.add(Script(id=1, code="latin", name="Latin", type="alphabet"))
            session.commit()
        if session.get(LanguageScript, ("en", 1)) is None:
            session.add(
                LanguageScript(
                    language_code="en",
                    script_id=1,
                    is_default=True,
                    learning_order=1,
                )
            )
            session.commit()

        owner = _create_user(
            session,
            username=f"owner_stats_{receiver.id}",
            email=f"owner_stats_{receiver.id}@example.com",
        )
        owner.lang_native = "en"
        owner.lang_learning = "en"
        session.add(owner)
        session.commit()

        topic = Topic(name="SharedStatsTopic", visibility=TopicVisibility.PRIVATE)
        session.add(topic)
        session.commit()
        session.refresh(topic)
        topic_id = topic.id

        session.add(
            UserTopic(
                user_id=owner.id,
                topic_id=topic_id,
                owner=True,
                liked=False,
                subscribed=False,
                shared=False,
                share_status=TopicShareStatus.NONE.value,
            )
        )
        session.add(
            UserTopic(
                user_id=receiver.id,
                topic_id=topic_id,
                owner=False,
                liked=False,
                subscribed=False,
                shared=True,
                share_status=TopicShareStatus.ACCEPTED.value,
                share_requested_by_user_id=owner.id,
                share_requested_at=now,
            )
        )

        concept = Concept(user_id=owner.id, term="SharedStatsCard")
        session.add(concept)
        session.commit()
        session.refresh(concept)

        session.add(ConceptTopic(concept_id=concept.id, topic_id=topic_id))

        lemma = Lemma(
            concept_id=concept.id,
            language_code="en",
            description="shared for stats",
            status="active",
            source="test",
        )
        session.add(lemma)
        session.commit()
        session.refresh(lemma)

        session.add(LemmaScript(lemma_id=lemma.id, script_id=1, text="SharedStatsCard"))
        session.commit()

    receiver_headers = {"Authorization": f"Bearer {create_access_token(data={'sub': str(receiver.id)})}"}
    response = client.post(
        "/api/v1/user-lemma-stats/leitner-distribution",
        headers=receiver_headers,
        json={
            "filter_config": {
                "topic_ids": str(topic_id),
                "include_without_topic": False,
            },
            "language_code": "en",
        },
    )
    assert response.status_code == 200
    payload = response.json()

    # Shared/private receiver cards must contribute to the chart (bin 0 for new)
    # and to the new-card counter used by Learn counters.
    assert payload["new_concepts_count"] >= 1
    assert any(int(row["bin"]) == 0 and int(row["count"]) >= 1 for row in payload["distribution"])


def test_leitner_skips_concept_filter_when_unrestricted():
    from app.schemas.filter import FilterConfig
    from app.services.user_lemma_stats_service.summary_leitner import (
        _concept_filters_active,
    )

    unrestricted = FilterConfig(user_id=1, visible_languages="lt")
    assert _concept_filters_active(unrestricted) is False

    with_topics = FilterConfig(user_id=1, topic_ids="1,2")
    assert _concept_filters_active(with_topics) is True

    with_search = FilterConfig(user_id=1, search="hello")
    assert _concept_filters_active(with_search) is True


def test_unrestricted_leitner_excludes_other_users_private_concepts(client, test_user: tuple):
    viewer, headers = test_user
    unique_term = f"private_other_{viewer.id}"

    def _leitner_new_count() -> int:
        response = client.post(
            "/api/v1/user-lemma-stats/leitner-distribution",
            headers=headers,
            json={"filter_config": {}, "language_code": "en"},
        )
        assert response.status_code == 200
        return int(response.json()["new_concepts_count"])

    with Session(engine) as session:
        if session.get(Language, "en") is None:
            session.add(Language(code="en", name="English"))
            session.commit()
        if session.get(Script, 1) is None:
            session.add(Script(id=1, code="latin", name="Latin", type="alphabet"))
            session.commit()
        if session.get(LanguageScript, ("en", 1)) is None:
            session.add(
                LanguageScript(
                    language_code="en",
                    script_id=1,
                    is_default=True,
                    learning_order=1,
                )
            )
            session.commit()

    before = _leitner_new_count()

    with Session(engine) as session:
        owner = _create_user(
            session,
            username=f"owner_private_{viewer.id}",
            email=f"owner_private_{viewer.id}@example.com",
        )
        owner.lang_native = "en"
        owner.lang_learning = "en"
        session.add(owner)
        session.commit()

        concept = Concept(term=unique_term, user_id=owner.id)
        session.add(concept)
        session.commit()
        session.refresh(concept)

        lemma = Lemma(
            concept_id=concept.id,
            language_code="en",
            description=unique_term,
            status="active",
            source="test",
        )
        session.add(lemma)
        session.commit()
        session.refresh(lemma)
        session.add(LemmaScript(lemma_id=lemma.id, script_id=1, text=unique_term))
        session.commit()

    assert _leitner_new_count() == before
