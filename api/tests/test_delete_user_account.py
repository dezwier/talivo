"""Account deletion keeps shared concepts and clears audit FKs."""
import uuid

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import Concept, ContentReport, Lemma, User, UserLemmaScript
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


def test_delete_user_account_preserves_reports_against_user(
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
        reporter_id = reporter.id

    with Session(engine) as session:
        delete_user_account(session, owner_id)

    with Session(engine) as session:
        assert session.get(User, owner_id) is None
        report = session.get(ContentReport, report_id)
        assert report is not None
        assert report.reported_by_user_id == reporter_id
        assert report.owned_by_user_id is None
        assert session.get(Concept, concept_id) is not None


def test_delete_user_account_detaches_user_reports_against_user(
    client: TestClient,
):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        reported = _create_user(
            session, f"del_target_{suffix}", f"del_target_{suffix}@example.com"
        )
        reporter = _create_user(
            session, f"del_user_rep_{suffix}", f"del_user_rep_{suffix}@example.com"
        )
        session.add(
            ContentReport(
                concept_id=None,
                reported_by_user_id=reporter.id,
                owned_by_user_id=reported.id,
                reported_user_id=reported.id,
                reason_code="harassment_or_abuse",
                report_target_type="user",
            )
        )
        session.commit()
        reported_id = reported.id
        reporter_id = reporter.id
        report = session.exec(
            select(ContentReport).where(ContentReport.reported_user_id == reported_id)
        ).first()
        assert report is not None
        report_id = report.id

    with Session(engine) as session:
        delete_user_account(session, reported_id)

    with Session(engine) as session:
        assert session.get(User, reported_id) is None
        report = session.get(ContentReport, report_id)
        assert report is not None
        assert report.reported_by_user_id == reporter_id
        assert report.reported_user_id is None
        assert report.owned_by_user_id is None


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
