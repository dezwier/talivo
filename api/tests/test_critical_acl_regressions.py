"""Critical ACL / data-loss regressions for recent security findings."""
from __future__ import annotations

import io
import uuid

import pytest
from fastapi.testclient import TestClient
from PIL import Image
from sqlmodel import Session, select

from app.core.database import engine
from app.core.exceptions import ValidationError
from app.models.models import Concept, UserLemmaScript
from app.services.image_service import get_user_image_path, save_user_image
from app.services.user_service import delete_all_user_data_keep_account
from app.utils.assets_utils import reset_assets_directory_cache
from conftest import _create_user
from tests.lessons.helpers import _create_concept_unit, _ensure_learning_language_and_script


def _minimal_jpeg_bytes() -> bytes:
    buf = io.BytesIO()
    Image.new("RGB", (8, 8), color=(20, 40, 60)).save(buf, format="JPEG")
    return buf.getvalue()


def test_concept_image_delete_requires_auth(client: TestClient):
    r = client.delete("/api/v1/concept-image/999999999")
    assert r.status_code in (401, 403)


def test_concept_image_upload_requires_auth(client: TestClient, test_user):
    user, _ = test_user
    with Session(engine) as session:
        concept = Concept(user_id=user.id, term=f"img_{uuid.uuid4().hex[:8]}")
        session.add(concept)
        session.commit()
        session.refresh(concept)
        cid = concept.id

    files = {"file": ("x.jpg", _minimal_jpeg_bytes(), "image/jpeg")}
    r = client.post(f"/api/v1/concept-image/upload/{cid}", files=files)
    assert r.status_code in (401, 403)


def test_concept_image_delete_forbidden_for_non_editor(client: TestClient, test_user):
    owner, _ = test_user
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        attacker = _create_user(
            session, f"img_atk_{suffix}", f"img_atk_{suffix}@example.com"
        )
        concept = Concept(user_id=owner.id, term=f"owned_{suffix}")
        session.add(concept)
        session.commit()
        session.refresh(concept)
        cid = concept.id
        from app.core.security import create_access_token

        attacker_headers = {
            "Authorization": f"Bearer {create_access_token(data={'sub': str(attacker.id)})}"
        }

    r = client.delete(f"/api/v1/concept-image/{cid}", headers=attacker_headers)
    assert r.status_code == 403


def test_concept_image_upload_allows_publish_secret(
    client: TestClient, test_user, monkeypatch
):
    user, _ = test_user
    monkeypatch.setattr(
        "app.api.v1.endpoints.concept_image.settings.assets_publish_secret",
        "publish-secret",
    )
    with Session(engine) as session:
        concept = Concept(user_id=user.id, term=f"pub_{uuid.uuid4().hex[:8]}")
        session.add(concept)
        session.commit()
        session.refresh(concept)
        cid = concept.id

    files = {"file": ("x.jpg", _minimal_jpeg_bytes(), "image/jpeg")}
    r = client.post(
        f"/api/v1/concept-image/upload/{cid}",
        files=files,
        headers={"X-Assets-Publish-Key": "publish-secret"},
    )
    assert r.status_code == 200


def test_dictionary_ignores_client_supplied_user_id(client: TestClient, test_user):
    """Authenticated caller cannot list another user's private cards via filter_config.user_id."""
    _viewer, headers = test_user
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        victim = _create_user(
            session, f"dict_vic_{suffix}", f"dict_vic_{suffix}@example.com"
        )
        _ensure_learning_language_and_script(session, victim.id)
        concept_id, _ = _create_concept_unit(
            session, victim.id, f"secret_{suffix}", with_user_lemma_script=False
        )
        victim_id = victim.id

    response = client.post(
        "/api/v1/dictionary",
        headers=headers,
        json={
            "filter_config": {
                "user_id": victim_id,
                "visible_languages": "en",
                "topic_ids": None,
                "include_without_topic": True,
                "has_images": None,
                "has_audio": None,
                "is_complete": None,
                "search": f"secret_{suffix}",
                "leitner_bins": None,
                "learning_status": None,
                "only_own_concepts": None,
            },
            "page": 1,
            "page_size": 20,
            "sort_by": "alphabetical",
        },
    )
    assert response.status_code == 200
    items = response.json()["items"]
    leaked = [
        item
        for item in items
        if item.get("concept_id") == concept_id
        or item.get("concept_term") == f"secret_{suffix}"
    ]
    assert leaked == []


def test_delete_all_user_data_preserves_other_users_srs(client: TestClient):
    suffix = uuid.uuid4().hex[:8]
    with Session(engine) as session:
        owner = _create_user(
            session, f"wipe_own_{suffix}", f"wipe_own_{suffix}@example.com"
        )
        other = _create_user(
            session, f"wipe_oth_{suffix}", f"wipe_oth_{suffix}@example.com"
        )
        _ensure_learning_language_and_script(session, owner.id)
        _ensure_learning_language_and_script(session, other.id)
        concept_id, lemma_id = _create_concept_unit(
            session, owner.id, f"shared_wipe_{suffix}", with_user_lemma_script=True
        )
        session.add(
            UserLemmaScript(
                user_id=other.id,
                lemma_id=lemma_id,
                script_id=1,
                leitner_bin=3,
            )
        )
        session.commit()
        owner_id = owner.id
        other_id = other.id

    with Session(engine) as session:
        delete_all_user_data_keep_account(session, owner_id)

    with Session(engine) as session:
        assert session.get(Concept, concept_id) is not None
        concept = session.get(Concept, concept_id)
        assert concept is not None
        assert concept.user_id is None
        other_uls = session.exec(
            select(UserLemmaScript).where(
                UserLemmaScript.user_id == other_id,
                UserLemmaScript.lemma_id == lemma_id,
            )
        ).first()
        assert other_uls is not None
        assert other_uls.leitner_bin == 3
        assert (
            session.exec(
                select(UserLemmaScript).where(UserLemmaScript.user_id == owner_id)
            ).first()
            is None
        )


def test_profile_username_path_traversal_rejected(tmp_path, monkeypatch):
    assets_root = tmp_path / "assets"
    monkeypatch.setenv("ASSETS_PATH", str(assets_root))
    reset_assets_directory_cache()
    from app.core import config

    monkeypatch.setattr(config.settings, "assets_path", str(assets_root))

    with pytest.raises(ValidationError):
        get_user_image_path("../42")
    with pytest.raises(ValidationError):
        save_user_image("../42", b"not-a-real-jpeg")


def test_register_rejects_path_traversal_username(client: TestClient):
    response = client.post(
        "/api/v1/auth/register",
        json={
            "username": "../evil",
            "email": f"evil_{uuid.uuid4().hex[:8]}@example.com",
            "password": "password123",
            "native_language": "en",
            "learning_language": "en",
        },
    )
    assert response.status_code == 422
