"""Content reports: GET /me for current user+concept, POST duplicate guard."""
from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import Concept, ContentReport, Language, Lemma


def _ensure_en_language(session: Session) -> None:
    if session.exec(select(Language).where(Language.code == "en")).first() is None:
        session.add(Language(code="en", name="English (British)"))
        session.flush()
    if session.exec(select(Language).where(Language.code == "nl")).first() is None:
        session.add(Language(code="nl", name="Dutch"))
        session.flush()


def test_get_me_no_report_returns_null(client: TestClient, test_user: tuple):
    """GET /content-reports/me?concept_id= with no prior report returns JSON null."""
    _, headers = test_user
    response = client.get(
        "/api/v1/content-reports/me",
        params={"concept_id": 999999},
        headers=headers,
    )
    assert response.status_code == 200
    assert response.text.strip() == "null"


def test_get_me_and_post_duplicate(client: TestClient, test_user: tuple):
    """POST creates report; GET /me returns it; second POST while pending is 409."""
    user, headers = test_user

    with Session(engine) as session:
        _ensure_en_language(session)
        concept = Concept(user_id=user.id, term="report_me")
        session.add(concept)
        session.flush()
        src = Lemma(concept_id=concept.id, language_code="en")
        tgt = Lemma(concept_id=concept.id, language_code="nl")
        session.add(src)
        session.add(tgt)
        session.commit()
        session.refresh(concept)
        session.refresh(src)
        session.refresh(tgt)
        cid, sid, tid = concept.id, src.id, tgt.id

    r1 = client.post(
        "/api/v1/content-reports",
        data={
            "concept_id": str(cid),
            "lemma_source_id": str(sid),
            "lemma_target_id": str(tid),
            "reason_code": "spam",
            "reason_text": "hello",
        },
        headers=headers,
    )
    assert r1.status_code == 201
    report_id = r1.json()["id"]

    r_get = client.get(
        "/api/v1/content-reports/me",
        params={"concept_id": cid},
        headers=headers,
    )
    assert r_get.status_code == 200
    body = r_get.json()
    assert body is not None
    assert body["id"] == report_id
    assert body["status"] == "new"
    assert body["reason_code"] == "spam"
    assert body["reason_text"] == "hello"
    assert body["has_screenshot"] is False
    assert "image_url" not in body

    r_dup = client.post(
        "/api/v1/content-reports",
        data={
            "concept_id": str(cid),
            "lemma_source_id": str(sid),
            "lemma_target_id": str(tid),
            "reason_code": "other",
        },
        headers=headers,
    )
    assert r_dup.status_code == 409
    assert "already" in r_dup.json()["detail"].lower()

    with Session(engine) as session:
        row = session.get(ContentReport, report_id)
        assert row is not None
        row.status = "resolved"
        session.add(row)
        session.commit()

    r_ok = client.post(
        "/api/v1/content-reports",
        data={
            "concept_id": str(cid),
            "lemma_source_id": str(sid),
            "lemma_target_id": str(tid),
            "reason_code": "other",
        },
        headers=headers,
    )
    assert r_ok.status_code == 201

    r_get2 = client.get(
        "/api/v1/content-reports/me",
        params={"concept_id": cid},
        headers=headers,
    )
    assert r_get2.status_code == 200
    body2 = r_get2.json()
    assert body2["status"] == "new"
    assert body2["reason_code"] == "other"


def test_deleting_reported_concept_removes_card_report(
    client: TestClient, test_user: tuple
):
    user, headers = test_user

    with Session(engine) as session:
        _ensure_en_language(session)
        concept = Concept(user_id=user.id, term="reported_delete")
        session.add(concept)
        session.flush()
        src = Lemma(concept_id=concept.id, language_code="en")
        tgt = Lemma(concept_id=concept.id, language_code="nl")
        session.add(src)
        session.add(tgt)
        session.commit()
        session.refresh(concept)
        session.refresh(src)
        session.refresh(tgt)
        cid, sid, tid = concept.id, src.id, tgt.id

    report = client.post(
        "/api/v1/content-reports",
        data={
            "concept_id": str(cid),
            "lemma_source_id": str(sid),
            "lemma_target_id": str(tid),
            "reason_code": "spam",
        },
        headers=headers,
    )
    assert report.status_code == 201
    report_id = report.json()["id"]

    delete_resp = client.delete(f"/api/v1/concepts/{cid}", headers=headers)
    assert delete_resp.status_code == 204

    with Session(engine) as session:
        assert session.get(ContentReport, report_id) is None
        assert session.get(Concept, cid) is None
        assert session.get(Lemma, sid) is None
        assert session.get(Lemma, tid) is None


def test_post_report_for_orphaned_concept_allows_null_owner(
    client: TestClient, test_user: tuple
):
    _, headers = test_user

    with Session(engine) as session:
        _ensure_en_language(session)
        concept = Concept(user_id=None, term="orphan_report")
        session.add(concept)
        session.flush()
        src = Lemma(concept_id=concept.id, language_code="en")
        tgt = Lemma(concept_id=concept.id, language_code="nl")
        session.add(src)
        session.add(tgt)
        session.commit()
        session.refresh(concept)
        session.refresh(src)
        session.refresh(tgt)
        cid, sid, tid = concept.id, src.id, tgt.id

    response = client.post(
        "/api/v1/content-reports",
        data={
            "concept_id": str(cid),
            "lemma_source_id": str(sid),
            "lemma_target_id": str(tid),
            "reason_code": "incorrect_or_misleading",
        },
        headers=headers,
    )
    assert response.status_code == 201

    with Session(engine) as session:
        row = session.get(ContentReport, response.json()["id"])
        assert row is not None
        assert row.owned_by_user_id is None


def test_get_me_screenshot_without_image_returns_404(
    client: TestClient, test_user: tuple
):
    """GET /content-reports/me/screenshot returns 404 when the report has no image."""
    user, headers = test_user

    with Session(engine) as session:
        _ensure_en_language(session)
        concept = Concept(user_id=user.id, term="report_no_shot")
        session.add(concept)
        session.flush()
        src = Lemma(concept_id=concept.id, language_code="en")
        tgt = Lemma(concept_id=concept.id, language_code="nl")
        session.add(src)
        session.add(tgt)
        session.commit()
        session.refresh(concept)
        session.refresh(src)
        session.refresh(tgt)
        cid, sid, tid = concept.id, src.id, tgt.id

    r1 = client.post(
        "/api/v1/content-reports",
        data={
            "concept_id": str(cid),
            "lemma_source_id": str(sid),
            "lemma_target_id": str(tid),
            "reason_code": "spam",
        },
        headers=headers,
    )
    assert r1.status_code == 201
    report_id = r1.json()["id"]

    r_shot = client.get(
        "/api/v1/content-reports/me/screenshot",
        params={"report_id": report_id},
        headers=headers,
    )
    assert r_shot.status_code == 404
