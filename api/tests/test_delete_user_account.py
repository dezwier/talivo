"""Account deletion keeps shared concepts and clears audit FKs."""
import uuid

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.grammar_question import GrammarQuestion
from app.models.models import (
    Concept,
    ContentReport,
    GrammarCatalog,
    Language,
    Lemma,
    User,
    UserGrammarCatalog,
    UserGrammarQuestion,
    UserLemmaScript,
)
from app.services.grammar_catalog_service.quiz import replace_quiz_for_catalog
from app.services.user_service import delete_user_account
from conftest import _create_user
from tests.lessons.helpers import _create_concept_unit, _ensure_learning_language_and_script


def test_delete_user_account_keeps_concepts_and_clears_user_fks(client: TestClient):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(
            session, f"del_owner_{suffix}", f"del_owner_{suffix}@example.com"
        )
        other = _create_user(
            session, f"del_other_{suffix}", f"del_other_{suffix}@example.com"
        )
        _ensure_learning_language_and_script(session, owner.id)
        _ensure_learning_language_and_script(session, other.id)
        concept_id, lemma_id = _create_concept_unit(
            session, owner.id, f"shared_{suffix}", with_user_lemma_script=True
        )
        session.add(
            UserLemmaScript(
                user_id=other.id,
                lemma_id=lemma_id,
                script_id=1,
                leitner_bin=1,
            )
        )
        concept = session.get(Concept, concept_id)
        assert concept is not None
        concept.updated_by_user_id = owner.id
        lemma = session.get(Lemma, lemma_id)
        assert lemma is not None
        lemma.updated_by_user_id = owner.id
        session.add(concept)
        session.add(lemma)
        session.commit()
        owner_id = owner.id
        other_id = other.id

    with Session(engine) as session:
        delete_user_account(session, owner_id)

    with Session(engine) as session:
        assert session.get(User, owner_id) is None
        concept = session.get(Concept, concept_id)
        assert concept is not None
        assert concept.user_id is None
        assert concept.updated_by_user_id is None
        lemma = session.get(Lemma, lemma_id)
        assert lemma is not None
        assert lemma.updated_by_user_id is None
        assert (
            session.exec(
                select(UserLemmaScript).where(UserLemmaScript.user_id == other_id)
            ).first()
            is not None
        )


def test_delete_user_account_removes_content_reports_owned_by_user(
    client: TestClient,
):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(
            session, f"del_cr_{suffix}", f"del_cr_{suffix}@example.com"
        )
        reporter = _create_user(
            session, f"del_rep_{suffix}", f"del_rep_{suffix}@example.com"
        )
        _ensure_learning_language_and_script(session, owner.id)
        concept_id, _ = _create_concept_unit(
            session, owner.id, f"reported_{suffix}", with_user_lemma_script=False
        )
        session.add(
            ContentReport(
                concept_id=concept_id,
                reported_by_user_id=reporter.id,
                owned_by_user_id=owner.id,
                reason_code="spam",
                report_target_type="card",
            )
        )
        session.commit()
        owner_id = owner.id
        report = session.exec(
            select(ContentReport).where(ContentReport.owned_by_user_id == owner_id)
        ).first()
        assert report is not None
        report_id = report.id

    with Session(engine) as session:
        delete_user_account(session, owner_id)

    with Session(engine) as session:
        assert session.get(User, owner_id) is None
        assert session.get(ContentReport, report_id) is None
        assert session.get(Concept, concept_id) is not None


def test_delete_account_endpoint_succeeds_with_concept_audit_refs(
    client: TestClient, test_user
):
    user, headers = test_user
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        _ensure_learning_language_and_script(session, user.id)
        concept_id, lemma_id = _create_concept_unit(
            session, user.id, f"api_del_{suffix}", with_user_lemma_script=True
        )
        concept = session.get(Concept, concept_id)
        assert concept is not None
        concept.updated_by_user_id = user.id
        lemma = session.get(Lemma, lemma_id)
        assert lemma is not None
        lemma.updated_by_user_id = user.id
        session.add(concept)
        session.add(lemma)
        session.commit()

    response = client.delete("/api/v1/auth/account", headers=headers)
    assert response.status_code == 204

    with Session(engine) as session:
        assert session.get(User, user.id) is None
        concept = session.get(Concept, concept_id)
        assert concept is not None
        assert concept.user_id is None
        assert concept.updated_by_user_id is None


def _ensure_lang(session: Session, code: str, name: str) -> None:
    if session.get(Language, code) is None:
        session.add(Language(code=code, name=name))
        session.flush()


def _seed_catalog_pin(session: Session, user_id: int) -> int:
    """Pin the user to a catalog generation. Returns the pin id."""
    _ensure_lang(session, "en", "English (British)")
    _ensure_lang(session, "it", "Italian")
    catalog = GrammarCatalog(
        native_language_code="en",
        learning_language_code="it",
        name="g.catalog.delete.feature",
        description="d",
        example="e",
        cefr="A1",
        step=1,
        title="T",
        article_description="D",
        text="body",
        model="test-model",
    )
    session.add(catalog)
    session.flush()
    pin = UserGrammarCatalog(
        user_id=user_id,
        native_language_code="en",
        learning_language_code="it",
        model="test-model",
    )
    session.add(pin)
    session.commit()
    session.refresh(pin)
    assert pin.id is not None
    return int(pin.id)


def _seed_quiz_attempt(session: Session, user_id: int) -> tuple[int, int]:
    """Returns (grammar_question_id, attempt_id) for a catalog quiz answer."""
    _ensure_lang(session, "en", "English (British)")
    catalog = GrammarCatalog(
        native_language_code="en",
        learning_language_code="en",
        name="g.quiz.delete.feature",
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
    replace_quiz_for_catalog(
        session,
        catalog,
        {
            "weight": "light",
            "questions": [
                {
                    "id": "mcq-1",
                    "chapter": 1,
                    "type": "mcq",
                    "prompt": "Which form is feminine?",
                    "explain": "la is feminine singular.",
                    "choices": [
                        {"id": "a", "text": "il"},
                        {"id": "b", "text": "la"},
                        {"id": "c", "text": "i"},
                        {"id": "d", "text": "gli"},
                    ],
                    "correct_id": "b",
                }
            ],
        },
    )
    session.commit()
    question = session.exec(
        select(GrammarQuestion).where(
            GrammarQuestion.grammar_catalog_id == int(catalog.id)
        )
    ).first()
    assert question is not None and question.id is not None
    attempt = UserGrammarQuestion(
        user_id=user_id,
        grammar_question_id=int(question.id),
        succeeded=True,
    )
    session.add(attempt)
    session.commit()
    session.refresh(attempt)
    assert attempt.id is not None
    return int(question.id), int(attempt.id)


def test_delete_user_account_removes_grammar_catalog_pin(client: TestClient):
    """Catalog pins FK to user.id; leftover rows block account delete on Postgres."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(
            session, f"del_pin_{suffix}", f"del_pin_{suffix}@example.com"
        )
        pin_id = _seed_catalog_pin(session, owner.id)
        owner_id = owner.id

    with Session(engine) as session:
        delete_user_account(session, owner_id)

    with Session(engine) as session:
        assert session.get(User, owner_id) is None
        assert session.get(UserGrammarCatalog, pin_id) is None


def test_delete_account_endpoint_succeeds_after_catalog_list(
    client: TestClient, test_user
):
    """GET /grammar-catalog pins the user; that pin must not block DELETE /auth/account."""
    user, headers = test_user
    with Session(engine) as session:
        _ensure_lang(session, "en", "English (British)")
        _ensure_lang(session, "it", "Italian")
        session.add(
            GrammarCatalog(
                native_language_code="en",
                learning_language_code="it",
                name="g.catalog.list.pin",
                description="d",
                example="e",
                cefr="A1",
                step=1,
                title="T",
                article_description="D",
                text="body",
                model="list-model",
            )
        )
        session.commit()

    listed = client.get(
        "/api/v1/grammar-catalog",
        params={"learning_language_code": "it", "native_language_code": "en"},
        headers=headers,
    )
    assert listed.status_code == 200
    with Session(engine) as session:
        pin = session.exec(
            select(UserGrammarCatalog).where(UserGrammarCatalog.user_id == user.id)
        ).first()
        assert pin is not None
        pin_id = pin.id

    response = client.delete("/api/v1/auth/account", headers=headers)
    assert response.status_code == 204

    with Session(engine) as session:
        assert session.get(User, user.id) is None
        assert session.get(UserGrammarCatalog, pin_id) is None


def test_delete_user_account_removes_grammar_question_attempts(client: TestClient):
    """Quiz attempts FK to user.id; leftover rows block account delete on Postgres."""
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(
            session, f"del_quiz_{suffix}", f"del_quiz_{suffix}@example.com"
        )
        question_id, attempt_id = _seed_quiz_attempt(session, owner.id)
        owner_id = owner.id

    with Session(engine) as session:
        delete_user_account(session, owner_id)

    with Session(engine) as session:
        assert session.get(User, owner_id) is None
        assert session.get(UserGrammarQuestion, attempt_id) is None
        question = session.get(GrammarQuestion, question_id)
        assert question is not None


def test_delete_account_endpoint_succeeds_with_quiz_attempts(
    client: TestClient, test_user
):
    user, headers = test_user
    with Session(engine) as session:
        question_id, attempt_id = _seed_quiz_attempt(session, user.id)

    response = client.delete("/api/v1/auth/account", headers=headers)
    assert response.status_code == 204

    with Session(engine) as session:
        assert session.get(User, user.id) is None
        assert session.get(UserGrammarQuestion, attempt_id) is None
        assert session.get(GrammarQuestion, question_id) is not None
