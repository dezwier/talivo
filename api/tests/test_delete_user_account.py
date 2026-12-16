"""Account deletion keeps shared concepts and clears audit FKs."""
import uuid

from factories import learn_in, make_user
from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import Concept, ContentReport, Lemma, User, UserLemmaScript
from app.services.user_service import delete_user_account
from tests.lessons.helpers import _create_concept_unit


def test_delete_user_account_keeps_concepts_and_clears_user_fks(client: TestClient):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = make_user(session, prefix="del_owner")
        other = make_user(session, prefix="del_other")
        learn_in(session, owner.id)
        learn_in(session, other.id)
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
        owner = make_user(session, prefix="del_cr")
        reporter = make_user(session, prefix="del_rep")
        learn_in(session, owner.id)
        concept_id, _ = _create_concept_unit(
            session, owner.id, f"reported_{suffix}", with_user_lemma_script=False
        )
        session.add(
            ContentReport(
                target_type="card",
                target_id=concept_id,
                reported_by_user_id=reporter.id,
                owned_by_user_id=owner.id,
                reason_code="spam",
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
        learn_in(session, user.id)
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

    response = client.delete("/api/v1/account", headers=headers)
    assert response.status_code == 204

    with Session(engine) as session:
        assert session.get(User, user.id) is None
        concept = session.get(Concept, concept_id)
        assert concept is not None
        assert concept.user_id is None
        assert concept.updated_by_user_id is None


def test_delete_user_account_removes_grammar_progress(client: TestClient):
    """user_grammar_catalog and user_grammar_question hold plain FKs to user: on Postgres
    the delete failed for anyone who had done a grammar quiz."""
    from app.models.models import GrammarCatalog, GrammarQuestion
    from app.models.user_grammar_catalog import UserGrammarCatalog
    from app.models.user_grammar_question import UserGrammarQuestion

    with Session(engine) as session:
        user = make_user(session, prefix="del_grammar")
        learn_in(session, user.id, "fr")
        catalog = GrammarCatalog(
            native_language_code="en", learning_language_code="fr",
            name=f"g.del.{uuid.uuid4().hex[:8]}", description="d", example="e", cefr="A1", step=1,
        )
        session.add(catalog)
        session.flush()
        question = GrammarQuestion(grammar_catalog_id=catalog.id, slug="q-1", type="mcq", prompt="p")
        session.add(question)
        session.flush()
        session.add(UserGrammarQuestion(user_id=user.id, grammar_question_id=question.id, succeeded=True))
        session.add(UserGrammarCatalog(
            user_id=user.id, native_language_code="en", learning_language_code="fr", model="m",
        ))
        session.commit()
        user_id = user.id

    with Session(engine) as session:
        delete_user_account(session, user_id)

    with Session(engine) as session:
        assert session.get(User, user_id) is None
        for model in (UserGrammarQuestion, UserGrammarCatalog):
            assert session.exec(select(model).where(model.user_id == user_id)).first() is None


# Every column that points at a user, and what account deletion does with it. A new table
# with a foreign key to user fails here until delete_user_account handles it (and it is
# added below): on Postgres an unhandled one makes the whole deletion fail.
USER_FOREIGN_KEYS = {
    ("ai_image_caption_usage_log", "user_id"),
    ("concept", "user_id"), ("concept", "updated_by_user_id"), ("concept_creation_log", "user_id"),
    ("content_report", "owned_by_user_id"), ("content_report", "reported_by_user_id"),
    ("flashcard_export", "user_id"), ("flashcard_export_log", "user_id"),
    ("lemma", "updated_by_user_id"), ("lesson", "user_id"),
    ("subscription", "user_id"), ("trophy", "user_id"), ("user_course", "user_id"),
    ("user_device_token", "user_id"), ("user_theory_card", "user_id"),
    ("user_grammar", "user_id"), ("user_grammar_catalog", "user_id"),
    ("user_grammar_question", "user_id"), ("user_grammar_read_event", "user_id"),
    ("user_lemma_script", "user_id"),
    ("user_notification", "user_id"), ("user_notification", "actor_user_id"),
    ("user_topic", "user_id"),
    ("user_topic", "share_requested_by_user_id"), ("user_user", "user_id1"),
    ("user_user", "user_id2"), ("user_user", "action_user_id"),
}


def test_every_foreign_key_to_user_is_handled_by_account_deletion():
    from sqlmodel import SQLModel

    found = {
        (table.name, fk.parent.name)
        for table in SQLModel.metadata.sorted_tables
        for fk in table.foreign_keys
        if fk.column.table.name == "user"
    }
    assert found == USER_FOREIGN_KEYS, (
        "Foreign keys to user changed; make delete_user_account delete or detach the new ones, "
        f"then update USER_FOREIGN_KEYS. New: {sorted(found - USER_FOREIGN_KEYS)}, "
        f"gone: {sorted(USER_FOREIGN_KEYS - found)}"
    )


def test_firebase_user_is_deleted_after_the_rows(client: TestClient, monkeypatch):
    """Firebase last (lfd-account SPEC): a failing row deletion keeps the sign-in, so the user can retry."""
    from app.services.user_service import destructive

    with Session(engine) as session:
        user = make_user(session, prefix="del_fb")
        user.firebase_uid = f"fb-{user.id}"
        session.add(user)
        session.commit()
        user_id, uid = user.id, user.firebase_uid

    row_left_at_firebase = []

    def delete_firebase(firebase_uid):
        with Session(engine) as other:
            row_left_at_firebase.append((firebase_uid, other.get(User, user_id)))

    monkeypatch.setattr(destructive, "delete_user_after_rows", delete_firebase)
    with Session(engine) as session:
        delete_user_account(session, user_id)

    assert row_left_at_firebase == [(uid, None)]


def test_a_failing_firebase_deletion_still_deletes_the_account(client: TestClient, monkeypatch):
    from lfd_account import firebase

    def down(firebase_uid):
        raise RuntimeError("firebase down")

    monkeypatch.setattr(firebase, "delete_user", down)
    with Session(engine) as session:
        user = make_user(session, prefix="del_fb_down")
        user.firebase_uid = f"fb-{user.id}"
        session.add(user)
        session.commit()
        user_id = user.id

    with Session(engine) as session:
        delete_user_account(session, user_id)

    with Session(engine) as session:
        assert session.get(User, user_id) is None
