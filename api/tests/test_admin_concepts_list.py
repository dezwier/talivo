"""Admin concept list and dimensions endpoints."""
from datetime import datetime

from sqlmodel import Session, select

from app.core.database import engine
from app.core.security import create_access_token
from app.models.models import Concept, Lemma, User
from app.models.language import Language
from fastapi.testclient import TestClient


def _admin_headers(session: Session) -> dict:
    admin = User(
        username="admin_concepts",
        email="admin_concepts@example.com",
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


def test_admin_concepts_list_requires_admin(client: TestClient, auth_headers: dict):
    response = client.get("/api/v1/admin/concepts", headers=auth_headers)
    assert response.status_code == 403


def test_admin_concepts_list_filters_and_sort(client: TestClient):
    with Session(engine) as session:
        if session.exec(select(Language).where(Language.code == "en")).first() is None:
            session.add(Language(code="en", name="English (British)"))
            session.flush()
        if session.exec(select(Language).where(Language.code == "fr")).first() is None:
            session.add(Language(code="fr", name="French"))
            session.flush()

        headers = _admin_headers(session)

        concept_a = Concept(
            user_id=1,
            term="Alpha card",
            cefr="A1",
            word_type="noun",
            created_at=datetime(2024, 6, 1, 12, 0, 0),
        )
        concept_b = Concept(
            user_id=2,
            term="Beta card",
            cefr="B1",
            word_type="verb",
            created_at=datetime(2024, 6, 3, 12, 0, 0),
        )
        session.add(concept_a)
        session.add(concept_b)
        session.flush()
        session.add(
            Lemma(concept_id=concept_a.id, language_code="en", entry_kind="word")
        )
        session.add(
            Lemma(concept_id=concept_b.id, language_code="fr", entry_kind="phrase")
        )
        session.commit()
        concept_a_id = concept_a.id

    response = client.get(
        "/api/v1/admin/concepts",
        params={
            "from": "2024-06-01",
            "to": "2024-06-30",
            "entry_kind": "word",
            "cefr": "A1",
            "word_type": "noun",
            "language": "en",
            "term_contains": "alpha",
            "description_contains": "",
            "sort_by": "term",
            "sort_dir": "asc",
        },
        headers=headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert data["total"] == 1
    assert len(data["items"]) == 1
    item = data["items"][0]
    assert item["id"] == concept_a_id
    assert item["term"] == "Alpha card"
    assert item["lemma_count"] == 1
    assert item["cefr"] == "A1"
    assert item["word_type"] == "noun"
    assert len(item["lemmas"]) == 1
    assert item["lemmas"][0]["language_code"] == "en"


def test_admin_concepts_list_description_filter(client: TestClient):
    with Session(engine) as session:
        headers = _admin_headers(session)
        concept = Concept(
            user_id=1,
            term="UniqueTermXYZ",
            description="OnlyThisDescriptionABC",
            created_at=datetime(2024, 7, 1, 12, 0, 0),
        )
        session.add(concept)
        session.commit()

    response = client.get(
        "/api/v1/admin/concepts",
        params={
            "from": "2024-07-01",
            "to": "2024-07-31",
            "description_contains": "OnlyThisDescription",
        },
        headers=headers,
    )
    assert response.status_code == 200
    data = response.json()
    assert data["total"] == 1
    assert data["items"][0]["term"] == "UniqueTermXYZ"

    response2 = client.get(
        "/api/v1/admin/concepts",
        params={
            "from": "2024-07-01",
            "to": "2024-07-31",
            "term_contains": "UniqueTermXYZ",
            "description_contains": "WrongDesc",
        },
        headers=headers,
    )
    assert response2.json()["total"] == 0


def test_admin_concepts_dimensions(client: TestClient):
    with Session(engine) as session:
        headers = _admin_headers(session)
        session.add(Concept(user_id=1, term="Dim test", cefr="A2", word_type="adj"))
        session.commit()

    response = client.get("/api/v1/admin/concepts/dimensions", headers=headers)
    assert response.status_code == 200
    data = response.json()
    assert "A2" in data["cefr_levels"]
    assert "adj" in data["word_types"]
    assert data["entry_kinds"] == ["word", "phrase", "sentence"]
