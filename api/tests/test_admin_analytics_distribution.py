"""Admin analytics distribution endpoints."""
from datetime import datetime

from sqlmodel import Session

from app.core.database import engine
from app.core.security import create_access_token
from app.models.models import Concept, Lemma, User
from app.models.language import Language
from fastapi.testclient import TestClient


def _admin_headers(session: Session) -> dict:
    admin = User(
        id=1,
        username="admin_analytics",
        email="admin_analytics@example.com",
        password=User.hash_password("password123"),
        lang_native="en",
        lang_learning="",
        is_admin=True,
    )
    session.add(admin)
    session.commit()
    session.refresh(admin)
    token = create_access_token(data={"sub": str(admin.id)})
    return {"Authorization": f"Bearer {token}"}


def _ensure_language(session: Session, code: str, name: str) -> None:
    if session.get(Language, code) is None:
        session.add(Language(code=code, name=name))
        session.flush()


def test_entry_kind_distribution_card_uses_word_type(client: TestClient):
    with Session(engine) as session:
        headers = _admin_headers(session)
        concept_noun = Concept(
            user_id=1,
            term="Noun card",
            word_type="noun",
            created_at=datetime(2024, 12, 1, 12, 0, 0),
        )
        concept_verb = Concept(
            user_id=1,
            term="Verb card",
            word_type="verb",
            created_at=datetime(2024, 12, 2, 12, 0, 0),
        )
        concept_sentence = Concept(
            user_id=1,
            term="Sentence card",
            word_type=None,
            created_at=datetime(2024, 12, 3, 12, 0, 0),
        )
        session.add(concept_noun)
        session.add(concept_verb)
        session.add(concept_sentence)
        session.commit()

    response = client.get(
        "/api/v1/admin/analytics/entry-kind-distribution",
        params={"from": "2024-12-01", "to": "2024-12-31", "scope": "card"},
        headers=headers,
    )
    assert response.status_code == 200
    by_category = {row["entry_kind"]: row["count"] for row in response.json()["rows"]}
    assert by_category == {"noun": 1, "verb": 1, "sentence": 1}


def test_entry_kind_distribution_lemma_uses_entry_kind(client: TestClient):
    with Session(engine) as session:
        headers = _admin_headers(session)
        _ensure_language(session, "en", "English (British)")
        _ensure_language(session, "fr", "French")
        concept = Concept(user_id=1, term="Lemma host", created_at=datetime(2024, 12, 10, 12, 0, 0))
        session.add(concept)
        session.flush()
        session.add(
            Lemma(
                concept_id=concept.id,
                language_code="en",
                entry_kind="word",
                created_at=datetime(2024, 12, 10, 12, 0, 0),
            )
        )
        session.add(
            Lemma(
                concept_id=concept.id,
                language_code="fr",
                entry_kind="phrase",
                created_at=datetime(2024, 12, 11, 12, 0, 0),
            )
        )
        session.commit()

    response = client.get(
        "/api/v1/admin/analytics/entry-kind-distribution",
        params={"from": "2024-12-01", "to": "2024-12-31", "scope": "lemma"},
        headers=headers,
    )
    assert response.status_code == 200
    by_kind = {row["entry_kind"]: row["count"] for row in response.json()["rows"]}
    assert by_kind == {"phrase": 1, "word": 1}
