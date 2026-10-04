"""HTTP-level smoke tests for routers that previously lacked direct coverage."""

from __future__ import annotations

import io
import uuid
from unittest.mock import AsyncMock, patch

import pytest
from fastapi.testclient import TestClient
from PIL import Image
from sqlmodel import Session

from app.core.database import engine
from app.models.models import Concept, Lemma
from app.core.security import create_access_token
from app.services.audio_service import get_audio_file_path
from tests.conftest import _create_user


def _minimal_jpeg_bytes() -> bytes:
    buf = io.BytesIO()
    Image.new("RGB", (8, 8), color=(200, 100, 50)).save(buf, format="JPEG")
    return buf.getvalue()


def test_concept_image_delete_unknown_returns_404(client: TestClient):
    r = client.delete("/api/v1/concept-image/999999999")
    assert r.status_code == 404


def test_concept_image_upload_unknown_returns_404(client: TestClient):
    files = {"file": ("x.jpg", _minimal_jpeg_bytes(), "image/jpeg")}
    r = client.post("/api/v1/concept-image/upload/999999999", files=files)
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
    r = client.post(f"/api/v1/concept-image/upload/{cid}", files=files)
    assert r.status_code == 200
    assert r.headers.get("content-type", "").startswith("image/")
    image_url = r.headers.get("x-image-url")
    assert image_url
    assert f"/assets/{cid}.jpg?v=" in image_url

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

    def fake_caption(_ctx: str, _img: bytes, _mime: str) -> str:
        return "A tiny test caption."

    monkeypatch.setattr(
        "app.api.v1.endpoints.concept_image.call_gemini_image_caption",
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


def test_lemma_audio_generate_requires_auth(client: TestClient):
    r = client.post(
        "/api/v1/lemma-audio/generate",
        json={"lemma_id": 1, "force": True, "term": "replaced"},
    )
    assert r.status_code in (401, 403)


def test_lemma_audio_generate_unknown_lemma_returns_404(client: TestClient, test_user):
    _, headers = test_user
    r = client.post(
        "/api/v1/lemma-audio/generate",
        headers=headers,
        json={"lemma_id": 999999999, "force": False},
    )
    assert r.status_code == 404


def test_lemma_audio_generate_returns_existing_file(client: TestClient, test_user):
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

    path = get_audio_file_path(lid)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(b"fake-mp3")

    r = client.post(
        "/api/v1/lemma-audio/generate",
        headers=headers,
        json={"lemma_id": lid, "force": False},
    )
    assert r.status_code == 200
    assert "audio" in r.headers.get("content-type", "")


def test_lemma_audio_generate_miss_enqueues_when_redis(client: TestClient, test_user):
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
    ) as enqueue:
        r = client.post(
            "/api/v1/lemma-audio/generate",
            headers=headers,
            json={"lemma_id": lid, "force": True, "term": "hello"},
        )
    assert r.status_code == 202
    body = r.json()
    assert body["job_id"] == "audio-job-1"
    assert body["status"] == "pending"
    enqueue.assert_awaited()
    assert enqueue.await_args.kwargs["term_override"] == "hello"


def test_lemma_audio_generate_stranger_cannot_replace_shared_audio(
    client: TestClient, test_user
):
    """A learner must not overwrite another card's public audio with client text."""
    owner, _ = test_user
    with Session(engine) as session:
        concept = Concept(user_id=owner.id, term=f"aud_{uuid.uuid4().hex[:8]}")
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
        stranger = _create_user(
            session,
            username=f"stranger_{uuid.uuid4().hex[:8]}",
            email=f"stranger_{uuid.uuid4().hex[:8]}@example.com",
            password="password123",
        )
        stranger_headers = {
            "Authorization": f"Bearer {create_access_token(data={'sub': str(stranger.id)})}"
        }

    path = get_audio_file_path(lid)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(b"original-mp3")

    with patch(
        "app.api.v1.endpoints.lemma_audio.jq.enqueue_lemma_audio_job",
        new_callable=AsyncMock,
        return_value="should-not-run",
    ) as enqueue:
        forced = client.post(
            "/api/v1/lemma-audio/generate",
            headers=stranger_headers,
            json={"lemma_id": lid, "force": True, "term": "attacker phrase"},
        )
        queued = client.post(
            "/api/v1/lemma-audio/generate",
            headers=stranger_headers,
            json={"lemma_id": lid, "force": False, "term": "attacker phrase"},
        )
        path.unlink()
        missing = client.post(
            "/api/v1/lemma-audio/generate",
            headers=stranger_headers,
            json={"lemma_id": lid, "force": False, "term": "attacker phrase"},
        )
    assert forced.status_code == 403
    assert queued.status_code == 200
    assert queued.content == b"original-mp3"
    assert missing.status_code == 403
    enqueue.assert_not_awaited()


def test_lemma_audio_generate_for_concept_empty(client: TestClient, test_user):
    _, headers = test_user
    r = client.post(
        "/api/v1/lemma-audio/generate-for-concept",
        headers=headers,
        json={"concept_id": 999999999},
    )
    assert r.status_code == 404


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


def test_user_relationships_get_self_returns_400(client: TestClient, test_user):
    user, headers = test_user
    r = client.get(f"/api/v1/user-relationships/{user.id}", headers=headers)
    assert r.status_code == 400


def test_user_relationships_get_unknown_target_returns_404(client: TestClient, test_user):
    _, headers = test_user
    r = client.get("/api/v1/user-relationships/999999999", headers=headers)
    assert r.status_code == 404


def test_user_relationships_get_none_when_no_row(client: TestClient, test_user):
    user_a, headers_a = test_user
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        user_b = _create_user(
            session,
            username=f"peer_{suffix}",
            email=f"peer_{suffix}@example.com",
        )
        bid = user_b.id

    r = client.get(f"/api/v1/user-relationships/{bid}", headers=headers_a)
    assert r.status_code == 200
    data = r.json()
    assert data["target_user_id"] == bid
    assert data["relationship_type"] == "none"


def test_user_relationships_friend_request_flow(client: TestClient, test_user):
    user_a, headers_a = test_user
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        user_b = _create_user(
            session,
            username=f"peer2_{suffix}",
            email=f"peer2_{suffix}@example.com",
        )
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
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        peer = _create_user(
            session,
            username=f"{label}_{suffix}",
            email=f"{label}_{suffix}@example.com",
        )
        peer_id = peer.id
    headers = {
        "Authorization": f"Bearer {create_access_token(data={'sub': str(peer_id)})}",
    }
    return peer_id, headers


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
