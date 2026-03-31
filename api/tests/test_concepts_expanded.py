"""Concepts endpoints: list, get by id, by-term, count, delete (auth)."""
from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import Concept, GrammarBreakdown, GrammarCatalog, GrammarCatalogLemma, Language, Lemma


def test_get_concepts_returns_200(client: TestClient):
    """GET /api/v1/concepts returns 200 and list."""
    response = client.get("/api/v1/concepts")
    assert response.status_code == 200
    assert isinstance(response.json(), list)


def test_get_concept_by_term_returns_200(client: TestClient):
    """GET /api/v1/concepts/by-term?term=foo returns 200 and list."""
    response = client.get("/api/v1/concepts/by-term", params={"term": "nonexistent"})
    assert response.status_code == 200
    data = response.json()
    assert isinstance(data, list)


def test_get_concept_count_total_returns_200(client: TestClient):
    """GET /api/v1/concepts/count/total returns 200 and count."""
    response = client.get("/api/v1/concepts/count/total")
    assert response.status_code == 200
    data = response.json()
    assert "count" in data
    assert isinstance(data["count"], int)


def test_get_concept_by_id_not_found_returns_404(client: TestClient):
    """GET /api/v1/concepts/999999 returns 404."""
    response = client.get("/api/v1/concepts/999999")
    assert response.status_code == 404


def test_delete_concept_requires_auth(client: TestClient):
    """DELETE /api/v1/concepts/1 without token returns 401 or 403."""
    response = client.delete("/api/v1/concepts/1")
    assert response.status_code in (401, 403)


def test_delete_concept_not_found_returns_404(client: TestClient, auth_headers: dict):
    """DELETE /api/v1/concepts/999999 with auth returns 404."""
    response = client.delete("/api/v1/concepts/999999", headers=auth_headers)
    assert response.status_code == 404


def test_delete_concept_removes_grammar_dependencies(
    client: TestClient,
    test_user: tuple,
):
    """DELETE /api/v1/concepts/{id} succeeds when grammar rows reference lemmas."""
    user, headers = test_user

    with Session(engine) as session:
        if session.exec(select(Language).where(Language.code == "en")).first() is None:
            session.add(Language(code="en", name="English (British)"))
            session.flush()

        concept = Concept(user_id=user.id, term="Delete me")
        session.add(concept)
        session.flush()

        lemma = Lemma(concept_id=concept.id, language_code="en", term="delete me")
        session.add(lemma)
        session.flush()

        grammar_catalog = GrammarCatalog(
            language_code="en",
            name="Test grammar",
            description="Test description",
            example="Test example",
            cefr="A1",
        )
        session.add(grammar_catalog)
        session.flush()

        session.add(
            GrammarCatalogLemma(
                grammar_catalog_id=grammar_catalog.id,
                lemma_id=lemma.id,
                confidence_score=0.9,
            )
        )
        session.add(
            GrammarBreakdown(
                lemma_id=lemma.id,
                explanation_language_code="en",
                explanation='[{"word_group":"delete me","explanation":"test"}]',
            )
        )
        session.commit()

        concept_id = concept.id
        lemma_id = lemma.id
        grammar_catalog_id = grammar_catalog.id

    response = client.delete(f"/api/v1/concepts/{concept_id}", headers=headers)
    assert response.status_code == 204

    with Session(engine) as session:
        assert session.get(Concept, concept_id) is None
        assert session.get(Lemma, lemma_id) is None
        assert session.exec(
            select(GrammarCatalogLemma).where(
                GrammarCatalogLemma.grammar_catalog_id == grammar_catalog_id,
                GrammarCatalogLemma.lemma_id == lemma_id,
            )
        ).first() is None
        assert session.exec(
            select(GrammarBreakdown).where(GrammarBreakdown.lemma_id == lemma_id)
        ).first() is None
