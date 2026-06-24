"""Account deletion keeps shared concepts and clears audit FKs."""
from datetime import datetime
import uuid

from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import (
    AdminCronRun,
    AppSetting,
    Concept,
    ContentReport,
    Lemma,
    User,
    UserLemmaScript,
)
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


def test_delete_user_account_anonymizes_content_reports_owned_by_user(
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
        session.add(
            ContentReport(
                concept_id=concept_id,
                reported_by_user_id=owner.id,
                owned_by_user_id=reporter.id,
                reason_code="other",
                report_target_type="card",
            )
        )
        session.commit()
        owner_id = owner.id
        owned_report = session.exec(
            select(ContentReport).where(ContentReport.owned_by_user_id == owner_id)
        ).first()
        filed_report = session.exec(
            select(ContentReport).where(ContentReport.reported_by_user_id == owner_id)
        ).first()
        assert owned_report is not None
        assert filed_report is not None
        owned_report_id = owned_report.id
        filed_report_id = filed_report.id
        reporter_id = reporter.id

    with Session(engine) as session:
        delete_user_account(session, owner_id)

    with Session(engine) as session:
        assert session.get(User, owner_id) is None
        owned_report = session.get(ContentReport, owned_report_id)
        assert owned_report is not None
        assert owned_report.owned_by_user_id is None
        assert owned_report.reported_by_user_id == reporter_id
        filed_report = session.get(ContentReport, filed_report_id)
        assert filed_report is not None
        assert filed_report.reported_by_user_id is None
        assert filed_report.owned_by_user_id == reporter_id
        assert session.get(Concept, concept_id) is not None


def test_delete_user_account_anonymizes_admin_audit_refs(client: TestClient):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        admin = _create_user(
            session, f"del_admin_{suffix}", f"del_admin_{suffix}@example.com"
        )
        admin.is_admin = True
        session.add(admin)
        session.flush()
        session.add(
            AppSetting(
                key=f"setting_{suffix}",
                value_json="true",
                updated_at=datetime.utcnow(),
                updated_by_user_id=admin.id,
            )
        )
        session.add(
            AdminCronRun(
                id=f"run-{suffix}",
                job_type="prefill_missing_images",
                status="completed",
                max_items=1,
                matched_concept_count=0,
                admin_user_id=admin.id,
                started_at=datetime.utcnow(),
                finished_at=datetime.utcnow(),
            )
        )
        session.commit()
        admin_id = admin.id
        setting_key = f"setting_{suffix}"
        run_id = f"run-{suffix}"

    with Session(engine) as session:
        delete_user_account(session, admin_id)

    with Session(engine) as session:
        assert session.get(User, admin_id) is None
        setting = session.get(AppSetting, setting_key)
        assert setting is not None
        assert setting.updated_by_user_id is None
        run = session.get(AdminCronRun, run_id)
        assert run is not None
        assert run.admin_user_id is None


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
