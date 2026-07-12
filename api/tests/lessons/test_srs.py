"""SRS recompute (split from test_lessons.py)."""
import json
import uuid

from fastapi.testclient import TestClient
from sqlmodel import Session, select
from datetime import datetime, timedelta

from app.core.database import engine
from app.models.models import (
    Concept,
    ConceptTopic,
    Exercise,
    GrammarBreakdown,
    Language,
    Lemma,
    LemmaScript,
    LanguageScript,
    Script,
    Topic,
    User,
    UserLemmaScript,
    Lesson,
    UserTopic,
)
from app.models.enums import TopicShareStatus, TopicVisibility
from app.services.platform_config import PlatformConfigKey, apply_patch

from tests.lessons.conftest import FILTER_CONFIG
from tests.lessons.helpers import _create_concept_unit, _ensure_learning_language_and_script

def test_recompute_srs_requires_auth(client: TestClient):
    """POST /api/v1/lessons/recompute-srs without token returns 401 or 403."""
    response = client.post("/api/v1/lessons/recompute-srs")
    assert response.status_code in (401, 403)



def test_recompute_srs_with_auth_returns_200(client: TestClient, auth_headers: dict):
    """POST /api/v1/lessons/recompute-srs with auth returns 200."""
    response = client.post(
        "/api/v1/lessons/recompute-srs",
        headers=auth_headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert "updated_count" in data or "message" in data or "detail" in data or data == {}


def test_complete_lesson_uses_default_fixed_bin_1_interval(
    client: TestClient,
    auth_headers: dict,
    test_user,
):
    user, _ = test_user
    now = datetime.utcnow()
    with Session(engine) as session:
        _ensure_learning_language_and_script(session, user.id)
        _, lemma_id = _create_concept_unit(
            session,
            user.id,
            term=f"SrsFixedBin1_{uuid.uuid4().hex[:6]}",
            with_user_lemma_script=False,
        )

    response = client.post(
        "/api/v1/lessons/complete",
        headers=auth_headers,
        json={
            "user_id": user.id,
            "kind": "new",
            "exercises": [
                {
                    "lemma_id": lemma_id,
                    "script_id": 1,
                    "exercise_type": "match_info_image",
                    "result": "success",
                    "start_time": now.isoformat() + "Z",
                    "end_time": (now + timedelta(seconds=10)).isoformat() + "Z",
                }
            ],
            "user_lemmas": [],
        },
    )
    assert response.status_code == 200

    with Session(engine) as session:
        row = session.exec(
            select(UserLemmaScript).where(
                UserLemmaScript.user_id == user.id,
                UserLemmaScript.lemma_id == lemma_id,
                UserLemmaScript.script_id == 1,
            )
        ).first()
        assert row is not None
        assert row.leitner_bin == 1
        assert row.next_review_at is not None
        assert row.last_review_time is not None
        assert row.next_review_at - row.last_review_time == timedelta(hours=3)


def test_srs_uses_configured_schedule_and_does_not_retroactively_recalculate(
    client: TestClient,
    auth_headers: dict,
    test_user,
):
    user, _ = test_user
    now = datetime.utcnow()
    untouched_next_review = now + timedelta(hours=50)

    with Session(engine) as session:
        _ensure_learning_language_and_script(session, user.id)
        _, due_lemma_id = _create_concept_unit(
            session,
            user.id,
            term=f"SrsDue_{uuid.uuid4().hex[:6]}",
            with_user_lemma_script=True,
            next_review_at=now - timedelta(minutes=10),
            leitner_bin=7,
        )
        _, untouched_lemma_id = _create_concept_unit(
            session,
            user.id,
            term=f"SrsUntouched_{uuid.uuid4().hex[:6]}",
            with_user_lemma_script=True,
            next_review_at=untouched_next_review,
            leitner_bin=4,
        )
        apply_patch(
            session,
            {
                PlatformConfigKey.LEITNER_REVIEW_BIN_7_HOURS.value: 50,
                PlatformConfigKey.LEITNER_REVIEW_BIN_8_PLUS_HOURS.value: 100,
                PlatformConfigKey.LEITNER_GRADUATION_BIN.value: 8,
            },
            admin_user_id=user.id,
        )

    response = client.post(
        "/api/v1/lessons/complete",
        headers=auth_headers,
        json={
            "user_id": user.id,
            "kind": "learned",
            "exercises": [
                {
                    "lemma_id": due_lemma_id,
                    "script_id": 1,
                    "exercise_type": "match_info_image",
                    "result": "success",
                    "start_time": now.isoformat() + "Z",
                    "end_time": (now + timedelta(seconds=12)).isoformat() + "Z",
                }
            ],
            "user_lemmas": [],
        },
    )
    assert response.status_code == 200

    with Session(engine) as session:
        updated = session.exec(
            select(UserLemmaScript).where(
                UserLemmaScript.user_id == user.id,
                UserLemmaScript.lemma_id == due_lemma_id,
                UserLemmaScript.script_id == 1,
            )
        ).first()
        assert updated is not None
        assert updated.leitner_bin == 8
        assert updated.graduated_at is not None
        assert updated.last_review_time is not None
        assert updated.next_review_at is not None
        assert updated.next_review_at - updated.last_review_time == timedelta(hours=100)

        untouched = session.exec(
            select(UserLemmaScript).where(
                UserLemmaScript.user_id == user.id,
                UserLemmaScript.lemma_id == untouched_lemma_id,
                UserLemmaScript.script_id == 1,
            )
        ).first()
        assert untouched is not None
        assert untouched.next_review_at == untouched_next_review

    with Session(engine) as session:
        apply_patch(
            session,
            {
                PlatformConfigKey.LEITNER_REVIEW_BIN_7_HOURS.value: None,
                PlatformConfigKey.LEITNER_REVIEW_BIN_8_PLUS_HOURS.value: None,
                PlatformConfigKey.LEITNER_GRADUATION_BIN.value: None,
            },
            admin_user_id=user.id,
        )


