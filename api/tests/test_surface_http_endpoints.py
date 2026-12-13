"""HTTP-level smoke tests for routers that previously lacked direct coverage."""

from __future__ import annotations

import io
import uuid
from unittest.mock import AsyncMock, patch

import pytest
from factories import bearer, make_user
from fastapi.testclient import TestClient
from PIL import Image
from sqlmodel import Session

from app.core.database import engine
from app.core.security import create_access_token
from app.models.models import Concept, Lemma
from app.services.audio_service import get_audio_file_path


def _minimal_jpeg_bytes() -> bytes:
    buf = io.BytesIO()
    Image.new("RGB", (8, 8), color=(200, 100, 50)).save(buf, format="JPEG")
    return buf.getvalue()


def test_concept_image_delete_unknown_returns_404(client: TestClient, test_user):
    r = client.delete("/api/v1/concept-image/999999999", headers=test_user[1])
    assert r.status_code == 404


def test_concept_image_upload_unknown_returns_404(client: TestClient, test_user):
    files = {"file": ("x.jpg", _minimal_jpeg_bytes(), "image/jpeg")}
    r = client.post("/api/v1/concept-image/upload/999999999", files=files, headers=test_user[1])
    assert r.status_code == 404


def test_concept_image_upload_happy_path(client: TestClient, test_user):
    user, _ = test_user
    with Session(engine) as session:
        concept = Concept(user_id=user.id, term=f"img_{uuid.uuid4().hex[:8]}")
        session.add(concept)
        session.commit()
        session.refresh(concept)
        cid = concept.id

    files = {"file": ("x.jpg", _minimal_jpeg_bytes(), "image/jpeg")}
    r = client.post(f"/api/v1/concept-image/upload/{cid}", files=files, headers=test_user[1])
    assert r.status_code == 200
    assert r.headers.get("content-type", "").startswith("image/")
    image_url = r.headers.get("x-image-url")
    assert image_url
    assert f"/assets/{cid}/" in image_url and ".webp?v=" in image_url
    assert r.headers["content-type"] == "image/webp"

    with Session(engine) as session:
        row = session.get(Concept, cid)
        assert row is not None
        assert row.image_mtime is not None
        assert f"?v={row.image_mtime}" in image_url


def test_concept_image_generate_caption_requires_auth(client: TestClient):
    files = {"file": ("x.jpg", _minimal_jpeg_bytes(), "image/jpeg")}
    data = {"context_prompt": "Describe briefly."}
    r = client.post("/api/v1/concept-image/generate-caption", files=files, data=data)
    assert r.status_code in (401, 403)


def test_concept_image_generate_caption_with_auth(
    client: TestClient,
    test_user,
    monkeypatch: pytest.MonkeyPatch,
):
    user, headers = test_user
    from datetime import datetime, timedelta, timezone

    from sqlmodel import Session

    from app.core.database import engine
    from app.models.subscription import Subscription

    with Session(engine) as session:
        session.add(
            Subscription(
                user_id=user.id,
                store="legacy",
                store_subscription_id=f"legacy-{user.id}",
                product_id="premium",
                status="active",
                expires_at_utc=datetime.now(timezone.utc) + timedelta(days=30),
            )
        )
        session.commit()

    def fake_caption(_ctx: str, _img: bytes, **_kwargs) -> str:
        return "A tiny test caption."

    monkeypatch.setattr(
        "app.api.v1.endpoints.concept_image.caption_image",
        fake_caption,
    )
    files = {"file": ("x.jpg", _minimal_jpeg_bytes(), "image/jpeg")}
    data = {"context_prompt": "Describe briefly."}
    r = client.post(
        "/api/v1/concept-image/generate-caption",
        files=files,
        data=data,
        headers=headers,
    )
    assert r.status_code == 200
    assert r.json() == {"caption": "A tiny test caption."}

    from sqlmodel import select

    from app.models.models import AiImageCaptionUsageLog

    def used() -> int:
        with Session(engine) as session:
            return len(session.exec(select(AiImageCaptionUsageLog)).all())

    assert used() == 1

    # A caption that fails gives its unit of the daily quota back.
    def failing_caption(_ctx: str, _img: bytes, **_kwargs) -> str:
        raise RuntimeError("model down")

    monkeypatch.setattr("app.api.v1.endpoints.concept_image.caption_image", failing_caption)
    failed = client.post(
        "/api/v1/concept-image/generate-caption",
        files={"file": ("x.jpg", _minimal_jpeg_bytes(), "image/jpeg")},
        data=data,
        headers=headers,
    )
    assert failed.status_code == 500
    assert used() == 1


def test_lemma_audio_generate_unknown_lemma_returns_404(client: TestClient):
    r = client.post(
        "/api/v1/lemma-audio/generate",
        json={"lemma_id": 999999999, "force": False},
    )
    assert r.status_code == 404


def test_lemma_audio_generate_returns_existing_file(client: TestClient, test_user):
    user, _ = test_user
    with Session(engine) as session:
        concept = Concept(user_id=user.id, term=f"aud_{uuid.uuid4().hex[:8]}")
        session.add(concept)
        session.flush()
        lemma = Lemma(
            concept_id=concept.id,
            language_code="en",
            entry_kind="word",
            description="d",
            status="active",
            source="test",
        )
        session.add(lemma)
        session.commit()
        session.refresh(lemma)
        lid = lemma.id

    path = get_audio_file_path(lid)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(b"fake-mp3")

    r = client.post(
        "/api/v1/lemma-audio/generate",
        json={"lemma_id": lid, "force": False},
    )
    assert r.status_code == 200
    assert "audio" in r.headers.get("content-type", "")


def test_lemma_audio_generate_miss_enqueues(client: TestClient, test_user):
    user, headers = test_user
    with Session(engine) as session:
        concept = Concept(user_id=user.id, term=f"aud_{uuid.uuid4().hex[:8]}")
        session.add(concept)
        session.flush()
        lemma = Lemma(
            concept_id=concept.id,
            language_code="en",
            entry_kind="word",
            description="d",
            status="active",
            source="test",
        )
        session.add(lemma)
        session.commit()
        session.refresh(lemma)
        lid = lemma.id

    with patch(
        "app.api.v1.endpoints.lemma_audio.jq.enqueue_lemma_audio_job",
        new_callable=AsyncMock,
        return_value="audio-job-1",
    ):
        r = client.post(
            "/api/v1/lemma-audio/generate",
            json={"lemma_id": lid, "force": True, "term": "hello"},
            headers=headers,
        )
        # Replacing the clip everyone hears: the card's editors only.
        assert client.post(
            "/api/v1/lemma-audio/generate", json={"lemma_id": lid, "force": True}
        ).status_code == 401
        other_headers = bearer(make_user(prefix="other"))
        assert client.post(
            "/api/v1/lemma-audio/generate", json={"lemma_id": lid, "force": True}, headers=other_headers
        ).status_code == 403
    assert r.status_code == 202
    body = r.json()
    assert body["job_id"] == "audio-job-1"
    assert body["status"] == "pending"


def test_lemma_audio_generate_for_concept_empty(client: TestClient, test_user):
    _, headers = test_user
    assert client.post(
        "/api/v1/lemma-audio/generate-for-concept", json={"concept_id": 999999999}
    ).status_code in (401, 403)
    r = client.post(
        "/api/v1/lemma-audio/generate-for-concept",
        json={"concept_id": 999999999},
        headers=headers,
    )
    assert r.status_code == 200
    body = r.json()
    assert body["generated"] == 0
    assert "No lemmas" in body["message"]


def test_flashcard_export_quota_requires_auth(client: TestClient):
    code = client.get("/api/v1/flashcard-export/quota").status_code
    assert code in (401, 403)


def test_flashcard_export_quota_authenticated(client: TestClient, test_user):
    _, headers = test_user
    r = client.get("/api/v1/flashcard-export/quota", headers=headers)
    assert r.status_code == 200
    data = r.json()
    assert "exported_this_week" in data
    assert "limit" in data


def test_flashcard_export_pdf_validation(client: TestClient, test_user):
    _, headers = test_user
    r = client.post(
        "/api/v1/flashcard-export/pdf",
        headers=headers,
        json={
            "concept_ids": [],
            "languages_front": ["en"],
            "languages_back": ["en"],
        },
    )
    assert r.status_code == 400


def test_flashcard_export_pdf_no_valid_concepts(client: TestClient, test_user):
    _, headers = test_user
    r = client.post(
        "/api/v1/flashcard-export/pdf",
        headers=headers,
        json={
            "concept_ids": [999999999],
            "languages_front": ["en"],
            "languages_back": ["en"],
        },
    )
    assert r.status_code == 404


def test_flashcard_export_pdf_skips_cards_the_user_may_not_see(client: TestClient, test_user):
    """Another user's private card is not exported, and a refused export costs no quota."""
    from factories import learn_in, make_card, make_user
    from sqlmodel import Session

    from app.core.database import engine

    _, headers = test_user
    with Session(engine) as session:
        owner = make_user(session)
        learn_in(session, owner, "en")
        private_id = make_card(session, user_id=owner.id, term="secret").lemma.concept_id
        session.commit()
    body = {"concept_ids": [private_id], "languages_front": ["en"], "languages_back": ["en"]}
    assert client.post("/api/v1/flashcard-export/pdf", headers=headers, json=body).status_code == 404
    quota = client.get("/api/v1/flashcard-export/quota", headers=headers).json()
    assert quota["exported_this_week"] == 0


def test_user_relationships_get_self_returns_self(client: TestClient, test_user):
    user, headers = test_user
    r = client.get(f"/api/v1/user-relationships/{user.id}", headers=headers)
    assert r.json()["relationship_type"] == "self"


def test_user_relationships_get_unknown_target_returns_404(client: TestClient, test_user):
    _, headers = test_user
    r = client.get("/api/v1/user-relationships/999999999", headers=headers)
    assert r.status_code == 404


def test_user_relationships_get_none_when_no_row(client: TestClient, test_user):
    user_a, headers_a = test_user
    with Session(engine) as session:
        user_b = make_user(session, prefix="peer")
        bid = user_b.id

    r = client.get(f"/api/v1/user-relationships/{bid}", headers=headers_a)
    assert r.status_code == 200
    data = r.json()
    assert data["target_user_id"] == bid
    assert data["relationship_type"] == "none"


def test_user_relationships_friend_request_flow(client: TestClient, test_user):
    user_a, headers_a = test_user
    with Session(engine) as session:
        user_b = make_user(session, prefix="peer2")
        bid = user_b.id
    headers_b = {
        "Authorization": f"Bearer {create_access_token(data={'sub': str(bid)})}",
    }

    r1 = client.post(
        "/api/v1/user-relationships/friend-request",
        headers=headers_a,
        json={"target_user_id": bid},
    )
    assert r1.status_code == 200
    assert r1.json()["relationship_type"] == "friend_pending"

    r2 = client.post(
        f"/api/v1/user-relationships/friend-request/{user_a.id}/accept",
        headers=headers_b,
    )
    assert r2.status_code == 200
    assert r2.json()["relationship_type"] == "friend"

    friends = client.get("/api/v1/user-relationships/friends/me", headers=headers_a)
    assert friends.status_code == 200
    assert bid in friends.json()


def _create_peer(label: str) -> tuple[int, dict[str, str]]:
    """Create a second user and return its id plus auth headers."""
    peer = make_user(prefix=label)
    return peer.id, bearer(peer)


def test_user_relationships_reject_friend_request(client: TestClient, test_user):
    user_a, headers_a = test_user
    bid, headers_b = _create_peer("reject")

    client.post(
        "/api/v1/user-relationships/friend-request",
        headers=headers_a,
        json={"target_user_id": bid},
    )

    # The sender cannot reject their own outgoing request.
    own = client.post(
        f"/api/v1/user-relationships/friend-request/{bid}/reject", headers=headers_a
    )
    assert own.status_code == 404

    rejected = client.post(
        f"/api/v1/user-relationships/friend-request/{user_a.id}/reject", headers=headers_b
    )
    assert rejected.status_code == 200
    assert rejected.json()["relationship_type"] == "none"

    again = client.post(
        f"/api/v1/user-relationships/friend-request/{user_a.id}/reject", headers=headers_b
    )
    assert again.status_code == 404


def test_user_relationships_cancel_friend_request(client: TestClient, test_user):
    user_a, headers_a = test_user
    bid, headers_b = _create_peer("cancel")

    client.post(
        "/api/v1/user-relationships/friend-request",
        headers=headers_a,
        json={"target_user_id": bid},
    )

    # The recipient has no outgoing request to cancel.
    wrong_side = client.post(
        f"/api/v1/user-relationships/friend-request/{user_a.id}/cancel", headers=headers_b
    )
    assert wrong_side.status_code == 404

    cancelled = client.post(
        f"/api/v1/user-relationships/friend-request/{bid}/cancel", headers=headers_a
    )
    assert cancelled.status_code == 200
    assert cancelled.json()["relationship_type"] == "none"


def test_user_relationships_remove_friend(client: TestClient, test_user):
    user_a, headers_a = test_user
    bid, headers_b = _create_peer("unfriend")

    client.post(
        "/api/v1/user-relationships/friend-request",
        headers=headers_a,
        json={"target_user_id": bid},
    )
    client.post(
        f"/api/v1/user-relationships/friend-request/{user_a.id}/accept", headers=headers_b
    )

    removed = client.post(
        f"/api/v1/user-relationships/friend/{bid}/remove", headers=headers_a
    )
    assert removed.status_code == 200
    assert removed.json()["relationship_type"] == "none"

    again = client.post(
        f"/api/v1/user-relationships/friend/{bid}/remove", headers=headers_a
    )
    assert again.status_code == 404


def test_user_relationships_block_is_idempotent_then_unblocks(client: TestClient, test_user):
    _, headers_a = test_user
    bid, _ = _create_peer("blocked")

    blocked = client.post(
        "/api/v1/user-relationships/block", headers=headers_a, json={"target_user_id": bid}
    )
    assert blocked.status_code == 200
    assert blocked.json()["relationship_type"] == "blocked"

    # Blocking again is a no-op rather than an error.
    repeat = client.post(
        "/api/v1/user-relationships/block", headers=headers_a, json={"target_user_id": bid}
    )
    assert repeat.status_code == 200
    assert repeat.json()["relationship_type"] == "blocked"

    unblocked = client.post(
        "/api/v1/user-relationships/unblock", headers=headers_a, json={"target_user_id": bid}
    )
    assert unblocked.status_code == 200
    assert unblocked.json()["relationship_type"] == "none"

    again = client.post(
        "/api/v1/user-relationships/unblock", headers=headers_a, json={"target_user_id": bid}
    )
    assert again.status_code == 404


def test_user_relationships_block_ownership_cannot_be_taken_over(client: TestClient, test_user):
    user_a, headers_a = test_user
    bid, headers_b = _create_peer("takeover")

    client.post(
        "/api/v1/user-relationships/block", headers=headers_a, json={"target_user_id": bid}
    )

    # B must not be able to seize the block and then lift it.
    seize = client.post(
        "/api/v1/user-relationships/block",
        headers=headers_b,
        json={"target_user_id": user_a.id},
    )
    assert seize.status_code == 409

    lift = client.post(
        "/api/v1/user-relationships/unblock",
        headers=headers_b,
        json={"target_user_id": user_a.id},
    )
    assert lift.status_code == 404


def test_user_relationships_friend_request_while_blocked_returns_409(client: TestClient, test_user):
    _, headers_a = test_user
    bid, _ = _create_peer("blockedreq")

    client.post(
        "/api/v1/user-relationships/block", headers=headers_a, json={"target_user_id": bid}
    )

    r = client.post(
        "/api/v1/user-relationships/friend-request",
        headers=headers_a,
        json={"target_user_id": bid},
    )
    assert r.status_code == 409


def _someone_elses_card() -> int:
    with Session(engine) as session:
        owner = make_user(session, prefix="img_owner")
        concept = Concept(user_id=owner.id, term=f"img_{uuid.uuid4().hex[:8]}")
        session.add(concept)
        session.commit()
        return concept.id


def test_concept_image_upload_and_delete_need_someone_who_may_edit_the_card(client: TestClient, test_user):
    """Card images are shared by every learner of the card: only its editors (creator, topic
    owners, admins) may replace or delete them, as the app's own edit rule says."""
    cid = _someone_elses_card()
    files = {"file": ("x.jpg", _minimal_jpeg_bytes(), "image/jpeg")}
    assert client.post(f"/api/v1/concept-image/upload/{cid}", files=files).status_code == 401
    assert client.delete(f"/api/v1/concept-image/{cid}").status_code == 401
    _, headers = test_user
    assert client.post(f"/api/v1/concept-image/upload/{cid}", files=files, headers=headers).status_code == 403
    assert client.delete(f"/api/v1/concept-image/{cid}", headers=headers).status_code == 403


def test_admin_may_replace_any_card_image(client: TestClient, admin_headers):
    cid = _someone_elses_card()
    files = {"file": ("x.jpg", _minimal_jpeg_bytes(), "image/jpeg")}
    assert client.post(f"/api/v1/concept-image/upload/{cid}", files=files, headers=admin_headers).status_code == 200
    assert client.delete(f"/api/v1/concept-image/{cid}", headers=admin_headers).status_code == 200


def _private_lemma(user_id: int) -> int:
    with Session(engine) as session:
        concept = Concept(user_id=user_id, term=f"priv_{uuid.uuid4().hex[:8]}")
        session.add(concept)
        session.flush()
        lemma = Lemma(
            concept_id=concept.id, language_code="en", entry_kind="word",
            description="d", status="active", source="test",
        )
        session.add(lemma)
        session.commit()
        session.refresh(lemma)
        assert lemma.id is not None
        return lemma.id


def test_lemma_audio_is_made_only_for_a_card_the_user_can_see(client: TestClient, test_user):
    user, _ = test_user
    lid = _private_lemma(user.id)
    get_audio_file_path(lid).unlink(missing_ok=True)  # no clip yet: one would have to be made
    other_headers = bearer(make_user(prefix="stranger"))
    with patch(
        "app.api.v1.endpoints.lemma_audio.jq.enqueue_lemma_audio_job",
        new_callable=AsyncMock,
        return_value="audio-job-2",
    ) as enqueue:
        body = {"lemma_id": lid, "force": False, "term": "anything"}
        assert client.post("/api/v1/lemma-audio/generate", json=body).status_code == 401
        assert client.post("/api/v1/lemma-audio/generate", json=body, headers=other_headers).status_code == 403
        assert enqueue.await_count == 0


def test_grammar_breakdown_of_a_card_the_user_cannot_see_is_not_found(client: TestClient, test_user):
    user, _ = test_user
    lid = _private_lemma(user.id)
    other_headers = bearer(make_user(prefix="stranger"))
    r = client.get(f"/api/v1/grammar-breakdown/{lid}?only_from_db=true", headers=other_headers)
    assert r.status_code == 404
    assert "not found" in r.json()["detail"].lower()
