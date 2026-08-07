"""Reset-my-data must wipe personal progress/social artifacts while keeping the account."""
from __future__ import annotations

import uuid
from datetime import datetime, timedelta

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import (
    AiImageCaptionUsageLog,
    ContentReport,
    GrammarArticle,
    GrammarCatalog,
    Language,
    Trophy,
    User,
    UserGrammar,
    UserGrammarReadEvent,
    UserUser,
)
from app.services.user_service import delete_all_user_data_keep_account
from conftest import _create_user
from tests.lessons.helpers import _create_concept_unit, _ensure_learning_language_and_script


def _seed_grammar_article(session: Session) -> int:
    if session.exec(select(Language).where(Language.code == "en")).first() is None:
        session.add(Language(code="en", name="English (British)"))
        session.flush()
    gc = GrammarCatalog(
        language_code="en",
        name=f"g.reset.{uuid.uuid4().hex[:8]}",
        description="d",
        example="e",
        cefr="A1",
        step=1,
    )
    session.add(gc)
    session.flush()
    ga = GrammarArticle(
        grammar_catalog_id=int(gc.id),
        language_code="en",
        title="T",
        description="D",
        text="body",
    )
    session.add(ga)
    session.commit()
    session.refresh(ga)
    return int(ga.id)


def test_delete_all_data_keep_account_wipes_trophies_grammar_friends_and_reports(
    client: TestClient,
):
    suffix = uuid.uuid4().hex[:8]
    now = datetime.utcnow()

    with Session(engine) as session:
        user = _create_user(
            session, f"reset_me_{suffix}", f"reset_me_{suffix}@example.com"
        )
        friend = _create_user(
            session, f"reset_fr_{suffix}", f"reset_fr_{suffix}@example.com"
        )
        _ensure_learning_language_and_script(session, user.id)
        concept_id, _ = _create_concept_unit(
            session, user.id, f"reset_card_{suffix}", with_user_lemma_script=False
        )
        article_id = _seed_grammar_article(session)

        user.full_name = "Reset Me"
        user.trophy_write_count = 2
        user.trophy_learn_count = 1
        user.trophy_graduate_count = 3
        session.add(user)
        session.add(
            Trophy(
                user_id=user.id,
                category="write",
                period_type="week",
                period_start=now - timedelta(days=7),
                rank=1,
                language_code="en",
            )
        )
        session.add(
            UserGrammar(
                user_id=user.id,
                grammar_article_id=article_id,
                is_favorite=True,
                total_read_seconds=120,
            )
        )
        session.add(
            UserGrammarReadEvent(
                user_id=user.id,
                grammar_article_id=article_id,
                learning_language="en",
                started_at=now - timedelta(minutes=10),
                ended_at=now - timedelta(minutes=5),
                duration_seconds=300,
            )
        )
        a, b = sorted((user.id, friend.id))
        session.add(
            UserUser(
                user_id1=a,
                user_id2=b,
                relationship_type="friend",
                action_user_id=user.id,
            )
        )
        session.add(
            ContentReport(
                concept_id=concept_id,
                reported_by_user_id=friend.id,
                owned_by_user_id=user.id,
                reason_code="spam",
                report_target_type="card",
            )
        )
        session.add(
            AiImageCaptionUsageLog(
                user_id=user.id,
                created_at=now,
            )
        )
        session.commit()
        user_id = user.id
        friend_id = friend.id
        username = user.username
        email = user.email

    with Session(engine) as session:
        delete_all_user_data_keep_account(session, user_id)

    with Session(engine) as session:
        kept = session.get(User, user_id)
        assert kept is not None
        assert kept.username == username
        assert kept.email == email
        assert kept.full_name is None
        assert kept.trophy_write_count == 0
        assert kept.trophy_learn_count == 0
        assert kept.trophy_graduate_count == 0

        assert (
            session.exec(select(Trophy).where(Trophy.user_id == user_id)).first()
            is None
        )
        assert (
            session.exec(
                select(UserGrammar).where(UserGrammar.user_id == user_id)
            ).first()
            is None
        )
        assert (
            session.exec(
                select(UserGrammarReadEvent).where(
                    UserGrammarReadEvent.user_id == user_id
                )
            ).first()
            is None
        )
        assert (
            session.exec(
                select(UserUser).where(
                    (UserUser.user_id1 == user_id)
                    | (UserUser.user_id2 == user_id)
                    | (UserUser.action_user_id == user_id)
                )
            ).first()
            is None
        )
        assert (
            session.exec(
                select(ContentReport).where(
                    (ContentReport.owned_by_user_id == user_id)
                    | (ContentReport.reported_by_user_id == user_id)
                    | (ContentReport.reported_user_id == user_id)
                )
            ).first()
            is None
        )
        assert (
            session.exec(
                select(AiImageCaptionUsageLog).where(
                    AiImageCaptionUsageLog.user_id == user_id
                )
            ).first()
            is None
        )
        # Friend account itself must remain.
        assert session.get(User, friend_id) is not None


def test_delete_all_data_endpoint_hides_public_trophies_after_wipe(
    client: TestClient, test_user: tuple
):
    user, headers = test_user
    now = datetime.utcnow()
    with Session(engine) as session:
        db_user = session.get(User, user.id)
        assert db_user is not None
        db_user.trophy_write_count = 4
        session.add(db_user)
        session.add(
            Trophy(
                user_id=user.id,
                category="learn",
                period_type="month",
                period_start=now.replace(day=1, hour=0, minute=0, second=0, microsecond=0),
                rank=2,
                language_code=None,
            )
        )
        session.commit()

    before = client.get(f"/api/v1/users/{user.id}/trophies")
    assert before.status_code == 200
    assert len(before.json()["trophies"]) >= 1

    wipe = client.delete("/api/v1/auth/all-data", headers=headers)
    assert wipe.status_code == 204

    after = client.get(f"/api/v1/users/{user.id}/trophies")
    assert after.status_code == 200
    assert after.json()["trophies"] == []

    profile = client.get(f"/api/v1/users/{user.id}")
    assert profile.status_code == 200
    body = profile.json()
    assert body["trophy_write_count"] == 0
    assert body["trophy_learn_count"] == 0
    assert body["trophy_graduate_count"] == 0
