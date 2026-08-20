"""Admin grammar feature read totals from user_grammar."""
from __future__ import annotations

import uuid

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import GrammarArticle, GrammarCatalog, Language, User
from app.models.user_grammar import UserGrammar
from app.services.admin_analytics_service import get_grammar_feature_user_grammar_read_seconds


def _seed_catalog_article_user(session: Session) -> tuple[int, int, int]:
    if session.exec(select(Language).where(Language.code == "en")).first() is None:
        session.add(Language(code="en", name="English (British)"))
        session.flush()
    gc = GrammarCatalog(
        native_language_code="en",
        learning_language_code="en",
        name="g.stats.feature",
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
    session.flush()
    suf = uuid.uuid4().hex[:8]
    user = User(
        username=f"ugread_u_{suf}",
        email=f"ugread_{suf}@test.local",
        password=User.hash_password("pw"),
        lang_native="en",
        lang_learning="en",
        full_name=None,
        image_url=None,
        leitner_interval_start=5,
        daily_goal=10,
    )
    session.add(user)
    session.commit()
    session.refresh(gc)
    session.refresh(ga)
    session.refresh(user)
    return int(gc.id), int(ga.id), int(user.id)


def test_get_grammar_feature_user_grammar_read_seconds_sums_total(client: TestClient):
    client.get("/health")
    with Session(engine) as session:
        cid, aid, uid = _seed_catalog_article_user(session)
        session.add(
            UserGrammar(
                user_id=uid,
                grammar_article_id=aid,
                is_favorite=False,
                total_read_seconds=300,
            )
        )
        session.commit()

    with Session(engine) as session:
        rows = get_grammar_feature_user_grammar_read_seconds(
            session,
            languages=["en-en"],
        )
    by_id = {r[0]: r for r in rows}
    assert cid in by_id
    assert by_id[cid][1] == 300
    assert by_id[cid][2] == 1
    assert by_id[cid][3] == 0


def test_get_grammar_feature_read_counts_favorites(client: TestClient):
    client.get("/health")
    with Session(engine) as session:
        cid, aid, uid = _seed_catalog_article_user(session)
        session.add(
            UserGrammar(
                user_id=uid,
                grammar_article_id=aid,
                is_favorite=True,
                total_read_seconds=0,
            )
        )
        session.commit()

    with Session(engine) as session:
        rows = get_grammar_feature_user_grammar_read_seconds(
            session,
            languages=["en-en"],
        )
    by_id = {r[0]: r for r in rows}
    assert cid in by_id
    assert by_id[cid][3] == 1


def test_get_grammar_feature_read_counts_distinct_users(client: TestClient):
    client.get("/health")
    with Session(engine) as session:
        cid, aid, uid1 = _seed_catalog_article_user(session)
        suf = uuid.uuid4().hex[:8]
        user2 = User(
            username=f"ugread_u2_{suf}",
            email=f"ugread2_{suf}@test.local",
            password=User.hash_password("pw"),
            lang_native="en",
            lang_learning="en",
            full_name=None,
            image_url=None,
            leitner_interval_start=5,
            daily_goal=10,
        )
        session.add(user2)
        session.commit()
        session.refresh(user2)
        uid2 = int(user2.id)
        session.add(
            UserGrammar(
                user_id=uid1,
                grammar_article_id=aid,
                is_favorite=False,
                total_read_seconds=100,
            )
        )
        session.add(
            UserGrammar(
                user_id=uid2,
                grammar_article_id=aid,
                is_favorite=False,
                total_read_seconds=200,
            )
        )
        session.commit()

    with Session(engine) as session:
        rows = get_grammar_feature_user_grammar_read_seconds(
            session,
            languages=["en-en"],
        )
    by_id = {r[0]: r for r in rows}
    assert cid in by_id
    assert by_id[cid][1] == 300
    assert by_id[cid][2] == 2
    assert by_id[cid][3] == 0
