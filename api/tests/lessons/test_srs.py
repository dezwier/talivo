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

from tests.lessons.conftest import FILTER_CONFIG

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


