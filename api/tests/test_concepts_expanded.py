"""Concepts endpoints: list, get by id, by-term, count, delete (auth)."""
import uuid

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.core.security import create_access_token
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicVisibility
from app.models.models import (
    Concept,
    ContentReport,
    GrammarBreakdown,
    GrammarCatalog,
    GrammarCatalogLemma,
    Language,
    LanguageScript,
    Lemma,
    LemmaScript,
    LemmaWord,
    Script,
    Topic,
    UserTopic,
)
from conftest import _create_user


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

        lemma = Lemma(concept_id=concept.id, language_code="en")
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


def test_delete_concept_with_lemma_script_and_word_succeeds(
    client: TestClient,
    test_user: tuple,
):
    """DELETE concept succeeds when lemma_script / lemma_word rows exist (FK is part of PK)."""
    user, headers = test_user
    suffix = uuid.uuid4().hex[:8]

    with Session(engine) as session:
        if session.exec(select(Language).where(Language.code == "en")).first() is None:
            session.add(Language(code="en", name="English (British)"))
            session.flush()

        script_id = 900000 + (int(suffix[:6], 16) % 99999)
        while session.get(Script, script_id) is not None:
            script_id += 1
        session.add(Script(id=script_id, code=f"latin_{suffix}", name="Latin", type="alphabet"))
        session.flush()

        if session.get(LanguageScript, ("en", script_id)) is None:
            session.add(
                LanguageScript(
                    language_code="en",
                    script_id=script_id,
                    is_default=True,
                    learning_order=1,
                )
            )
            session.flush()

        concept = Concept(user_id=user.id, term=f"delete_ls_{suffix}")
        session.add(concept)
        session.flush()

        lemma = Lemma(concept_id=concept.id, language_code="en")
        session.add(lemma)
        session.flush()

        session.add(LemmaScript(lemma_id=lemma.id, script_id=script_id, text="hello"))
        session.add(LemmaWord(lemma_id=lemma.id, pos="noun"))
        session.commit()

        concept_id = concept.id
        lemma_id = lemma.id

    response = client.delete(f"/api/v1/concepts/{concept_id}", headers=headers)
    assert response.status_code == 204

    with Session(engine) as session:
        assert session.get(Concept, concept_id) is None
        assert session.get(Lemma, lemma_id) is None
        assert (
            session.exec(select(LemmaScript).where(LemmaScript.lemma_id == lemma_id)).first()
            is None
        )
        assert (
            session.exec(select(LemmaWord).where(LemmaWord.lemma_id == lemma_id)).first()
            is None
        )


def test_delete_concept_removes_content_reports(
    client: TestClient,
    test_user: tuple,
):
    """DELETE concept succeeds when pending reports reference its lemmas."""
    user, headers = test_user
    suffix = uuid.uuid4().hex[:8]

    with Session(engine) as session:
        reporter = _create_user(
            session, f"reporter_{suffix}", f"reporter_{suffix}@example.com"
        )
        if session.exec(select(Language).where(Language.code == "en")).first() is None:
            session.add(Language(code="en", name="English (British)"))
            session.flush()
        if session.exec(select(Language).where(Language.code == "nl")).first() is None:
            session.add(Language(code="nl", name="Dutch"))
            session.flush()

        concept = Concept(user_id=user.id, term=f"reported_delete_{suffix}")
        session.add(concept)
        session.flush()
        src = Lemma(concept_id=concept.id, language_code="en")
        tgt = Lemma(concept_id=concept.id, language_code="nl")
        session.add(src)
        session.add(tgt)
        session.flush()
        report = ContentReport(
            concept_id=concept.id,
            lemma_source_id=src.id,
            lemma_target_id=tgt.id,
            reported_by_user_id=reporter.id,
            owned_by_user_id=user.id,
            reason_code="spam",
            report_target_type="card",
        )
        session.add(report)
        session.commit()
        concept_id = concept.id
        src_id = src.id
        tgt_id = tgt.id
        report_id = report.id

    response = client.delete(f"/api/v1/concepts/{concept_id}", headers=headers)
    assert response.status_code == 204

    with Session(engine) as session:
        assert session.get(ContentReport, report_id) is None
        assert session.get(Concept, concept_id) is None
        assert session.get(Lemma, src_id) is None
        assert session.get(Lemma, tgt_id) is None


def test_admin_update_concept_preserves_other_users_topic(client: TestClient):
    """Admin editing a concept must not drop topic links they cannot manage."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(
            session, f"owner_{suffix}", f"owner_{suffix}@example.com"
        )
        admin = _create_user(
            session, f"admin_{suffix}", f"admin_{suffix}@example.com"
        )
        admin.is_admin = True
        session.add(admin)
        session.commit()
        session.refresh(admin)

        topic = Topic(name=f"Owner deck {suffix}", visibility=TopicVisibility.PRIVATE)
        session.add(topic)
        session.flush()
        session.add(
            UserTopic(
                user_id=owner.id,
                topic_id=topic.id,
                owner=True,
                liked=False,
                subscribed=False,
                shared=False,
            )
        )
        concept = Concept(user_id=owner.id, term="keep topic")
        session.add(concept)
        session.flush()
        session.add(ConceptTopic(concept_id=concept.id, topic_id=topic.id))
        session.commit()
        concept_id = concept.id
        topic_id = topic.id
        admin_id = admin.id

    admin_headers = {
        "Authorization": f"Bearer {create_access_token(data={'sub': str(admin_id)})}"
    }
    response = client.put(
        f"/api/v1/concepts/{concept_id}",
        json={"term": "updated term", "topic_ids": []},
        headers=admin_headers,
    )
    assert response.status_code == 200
    assert response.json()["topic_ids"] == [topic_id]

    with Session(engine) as session:
        links = session.exec(
            select(ConceptTopic).where(ConceptTopic.concept_id == concept_id)
        ).all()
        assert [link.topic_id for link in links] == [topic_id]
