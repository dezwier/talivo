"""Content reports (shared lfd-moderation): released-app field names, new names, admin queue."""
from factories import admin_headers, ensure_lang
from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import Concept, ContentReport, Language, Lemma


def _ensure_en_language(session: Session) -> None:
    if session.exec(select(Language).where(Language.code == "en")).first() is None:
        session.add(Language(code="en", name="English (British)"))
        session.flush()
    ensure_lang(session, "nl", "Dutch")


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


def test_user_report_admin_queue_and_deleting_reported_concept(
    client: TestClient, test_user: tuple
):
    """New field names, user reports, the admin queue, and a reported card can still be deleted."""
    import io

    from PIL import Image

    from app.models.models import User
    from app.services.concept_service.deletion import delete_concept_and_associated_resources

    user, headers = test_user
    with Session(engine) as session:
        _ensure_en_language(session)
        other = User(username=f"other_{user.id}", email=f"other_{user.id}@example.com",
                     lang_native="en", lang_learning="")
        session.add(other)
        session.flush()
        concept = Concept(user_id=other.id, term="queue_me")
        session.add(concept)
        session.commit()
        cid, other_id = concept.id, other.id

    shot = io.BytesIO()
    Image.new("RGB", (8, 4), "blue").save(shot, format="JPEG")
    r = client.post(
        "/api/v1/content-reports",
        data={"target_type": "card", "target_id": str(cid), "reason_code": "spam"},
        files={"screenshot": ("s.jpg", shot.getvalue(), "image/jpeg")},
        headers=headers,
    )
    assert r.status_code == 201, r.text
    card_report = r.json()["id"]
    assert client.get(
        "/api/v1/content-reports/me/screenshot", params={"report_id": card_report}, headers=headers
    ).content[:4] == b"\x89PNG"

    assert client.post(
        "/api/v1/content-reports",
        data={"target_type": "user", "target_id": str(user.id), "reason_code": "spam"},
        headers=headers,
    ).status_code == 400
    r = client.post(
        "/api/v1/content-reports",
        data={"report_target_type": "user", "reported_user_id": str(other_id), "reason_code": "spam"},
        headers=headers,
    )
    assert r.status_code == 201, r.text
    me = client.get(
        "/api/v1/content-reports/me",
        params={"report_target_type": "user", "reported_user_id": other_id},
        headers=headers,
    ).json()
    assert me["target_type"] == "user" and me["target_id"] == other_id

    admin = admin_headers()
    assert client.get("/api/v1/admin/content-reports", headers=headers).status_code == 403
    queue = client.get(
        "/api/v1/admin/content-reports", params={"target_type": "card"}, headers=admin
    ).json()
    item = next(i for i in queue["items"] if i["id"] == card_report)
    assert item["target_label"] == "queue_me" and item["owned_by_user_id"] == other_id
    assert item["has_screenshot"] is True
    assert client.get(
        f"/api/v1/admin/content-reports/{card_report}/screenshot", headers=admin
    ).status_code == 200
    assert client.patch(
        f"/api/v1/admin/content-reports/{card_report}", json={"priority": 3}, headers=admin
    ).json()["priority"] == 3

    with Session(engine) as session:
        delete_concept_and_associated_resources(session, cid)
    queue = client.get("/api/v1/admin/content-reports", params={"target_type": "card"}, headers=admin).json()
    assert next(i for i in queue["items"] if i["id"] == card_report)["target_label"].endswith("(deleted)")


def test_withdrawing_a_report_deletes_its_screenshot(client: TestClient, test_user: tuple):
    """Screenshots live under assets/ in the media store; a withdrawn report takes its file along."""
    import io

    from PIL import Image

    from app.models.models import User
    from app.services.moderation import _store

    user, headers = test_user
    with Session(engine) as session:
        _ensure_en_language(session)
        other = User(username=f"shot_{user.id}", email=f"shot_{user.id}@example.com",
                     lang_native="en", lang_learning="")
        session.add(other)
        session.commit()
        other_id = other.id

    shot = io.BytesIO()
    Image.new("RGB", (8, 4), "blue").save(shot, format="JPEG")
    r = client.post(
        "/api/v1/content-reports",
        data={"target_type": "user", "target_id": str(other_id), "reason_code": "spam"},
        files={"screenshot": ("s.jpg", shot.getvalue(), "image/jpeg")},
        headers=headers,
    )
    assert r.status_code == 201, r.text
    report_id = r.json()["id"]
    with Session(engine) as session:
        key = session.get(ContentReport, report_id).image_url
    assert _store().get(key) is not None

    assert client.delete("/api/v1/content-reports/me", params={"report_id": report_id}, headers=headers).status_code == 204
    assert _store().get(key) is None
