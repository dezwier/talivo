"""Unified daily generation quota (concepts + grammar breakdown + lemma regen)."""
import uuid

from sqlmodel import Session

from app.core.database import engine
from app.core.security import create_access_token
from app.models.models import User
from app.services.concept_service import (
    get_daily_concept_creation_count,
    get_daily_concept_limit,
    log_concept_creation_for_quota,
)
from app.services.platform_config import reset_cache_for_tests


def _user(session: Session) -> tuple[User, dict]:
    user = User(
        username=f"quota_{uuid.uuid4().hex[:8]}",
        email=f"quota_{uuid.uuid4().hex[:8]}@example.com",
        password=User.hash_password("password123"),
        lang_native="en",
        lang_learning="lt",
        is_admin=False,
    )
    session.add(user)
    session.commit()
    session.refresh(user)
    token = create_access_token(data={"sub": str(user.id)})
    return user, {"Authorization": f"Bearer {token}"}


def test_grammar_breakdown_logs_unified_concept_counter():
    reset_cache_for_tests()
    with Session(engine) as session:
        user, _ = _user(session)
        assert get_daily_concept_creation_count(session, user.id) == 0
        log_concept_creation_for_quota(session, user.id)
        session.commit()
        assert get_daily_concept_creation_count(session, user.id) == 1


def test_grammar_breakdown_daily_quota_endpoint_uses_concept_pool(client):
    reset_cache_for_tests()
    with Session(engine) as session:
        user, headers = _user(session)
        log_concept_creation_for_quota(session, user.id)
        session.commit()

    quota_resp = client.get("/api/v1/grammar-breakdown/daily-quota", headers=headers)
    assert quota_resp.status_code == 200
    data = quota_resp.json()
    assert data["limit"] == get_daily_concept_limit(False)
    assert data["used_today"] >= 1
