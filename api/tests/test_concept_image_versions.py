"""Concept images keep a version per image model; a user sees their pick, older versions as fallback."""
from unittest.mock import patch

import pytest
from factories import bearer, learn_in, make_card, make_user
from sqlmodel import Session, select

from app.core import config
from app.core.database import engine
from app.models.models import Concept, ConceptImage
from app.schemas.concept import GenerateImageRequest
from app.services import ai_model_service
from app.services.admin_cards.candidates import image_candidates
from app.services.admin_cards.filters import CardsFilter
from app.services.image_service import versions
from app.services.image_service.service import (
    generate_concept_image_logic,
    get_concept_image_url,
    save_concept_image,
)
from app.utils.assets_utils import reset_assets_directory_cache

NEW, OLD = "gpt-image-2", "gpt-5-mini"

# The admin's list, newest first; a test reorders it as the admin would.
ADMIN_ORDER = [NEW, OLD]


def admin_puts_first(model: str | None) -> None:
    """The admin's list with ``model`` on top (None: back to newest first)."""
    ADMIN_ORDER[:] = [NEW, OLD] if model is None else [model] + [m for m in (NEW, OLD) if m != model]



@pytest.fixture
def assets(tmp_path, monkeypatch):
    root = tmp_path / "assets"
    monkeypatch.setattr(config.settings, "assets_path", str(root))
    monkeypatch.setattr(config.settings, "media_public_url", "")
    monkeypatch.setattr(config.settings, "assets_publish_base_url", "")
    reset_assets_directory_cache()
    yield root
    reset_assets_directory_cache()


@pytest.fixture
def two_image_models(monkeypatch):
    ADMIN_ORDER[:] = [NEW, OLD]
    monkeypatch.setattr(ai_model_service, "admin_models", lambda kind: list(ADMIN_ORDER))
    monkeypatch.setattr(ai_model_service, "current_model", lambda kind: NEW)
    for where in (
        "app.services.image_service.versions.admin_models",
    ):
        monkeypatch.setattr(where, lambda kind: list(ADMIN_ORDER))
    for where in (
        "app.services.image_service.service.current_model",
        "app.api.v1.endpoints.concept_image.current_model",
        "app.services.admin_cards.candidates.current_model",
    ):
        monkeypatch.setattr(where, lambda kind: NEW)


def _concept_with_legacy_image(assets_root, user_id=None) -> int:
    """A concept whose image predates versions (as migration 188 leaves it)."""
    with Session(engine) as session:
        concept = Concept(term="bank", user_id=user_id, image_mtime=100)
        session.add(concept)
        session.flush()
        session.add(ConceptImage(
            concept_id=concept.id, model=OLD, asset_path=f"/assets/{concept.id}.webp", mtime=100,
        ))
        session.commit()
        cid = concept.id
    assets_root.mkdir(parents=True, exist_ok=True)
    (assets_root / f"{cid}.webp").write_bytes(b"old")
    return cid


def test_model_names_make_safe_paths():
    assert versions.version_asset_path(7, "gpt-image-1") == "/assets/7/gpt-image-1.webp"
    assert versions.version_asset_path(7, "../../etc/passwd") == "/assets/7/etc-passwd.webp"
    assert versions.version_asset_path(7, "org/model:v2") == "/assets/7/org-model-v2.webp"
    assert versions.version_asset_path(7, "..") == "/assets/7/model.webp"


@pytest.mark.usefixtures("two_image_models")
def test_a_new_model_adds_its_version_and_keeps_the_old_one(assets):
    cid = _concept_with_legacy_image(assets)
    # Only the old version: the newest-first order falls back to it.
    assert get_concept_image_url(cid) == f"/assets/{cid}.webp?v=100"

    save_concept_image(cid, b"new", model=NEW)

    assert (assets / f"{cid}.webp").read_bytes() == b"old"
    assert (assets / str(cid) / f"{NEW}.webp").read_bytes() == b"new"
    with Session(engine) as session:
        rows = {r.model: r for r in session.exec(select(ConceptImage)).all()}
        assert set(rows) == {OLD, NEW}
        new_mtime = rows[NEW].mtime
        assert session.get(Concept, cid).image_mtime == new_mtime
        assert versions.concept_image_urls(session, [cid]) == {cid: f"/assets/{cid}/{NEW}.webp?v={new_mtime}"}
        assert versions.concept_image_urls(session, [cid], [OLD, NEW]) == {cid: f"/assets/{cid}.webp?v=100"}
        # A model off the admin's list is hidden.
        assert versions.concept_image_urls(session, [cid], ["gpt-4o"]) == {}

    # Replacing a version keeps its path and changes its cache-buster only.
    save_concept_image(cid, b"newer", model=NEW)
    assert (assets / str(cid) / f"{NEW}.webp").read_bytes() == b"newer"
    with Session(engine) as session:
        assert session.get(ConceptImage, (cid, NEW)).mtime > new_mtime
        assert session.get(ConceptImage, (cid, OLD)).mtime == 100


@pytest.mark.usefixtures("two_image_models")
def test_generation_stores_the_version_of_the_model_that_made_it(assets):
    cid = _concept_with_legacy_image(assets)
    with Session(engine) as session, patch(
        "app.services.image_service.service.generate_concept_image",
        return_value=(b"made", {"model_name": NEW, "images_generated": 1}),
    ):
        generate_concept_image_logic(session, GenerateImageRequest(concept_id=cid))
        session.commit()
    assert (assets / str(cid) / f"{NEW}.webp").read_bytes() == b"made"
    assert (assets / f"{cid}.webp").read_bytes() == b"old"


@pytest.mark.usefixtures("two_image_models")
def test_dictionary_and_concept_show_the_admins_first_model(client, assets):
    with Session(engine) as session:
        user = make_user(session)
        script_id = learn_in(session, user)
        card = make_card(session, user_id=user.id, term="bank", script_id=script_id)
        cid = session.exec(select(Concept.id).order_by(Concept.id.desc())).first()
        assert card.lemma_id is not None
        session.add(ConceptImage(concept_id=cid, model=OLD, asset_path=f"/assets/{cid}.webp", mtime=100))
        session.add(ConceptImage(concept_id=cid, model=NEW, asset_path=f"/assets/{cid}/{NEW}.webp", mtime=200))
        session.get(Concept, cid).image_mtime = 200
        session.commit()
        headers = bearer(user)
        user_id = user.id

    def image_urls():
        r = client.post("/api/v1/dictionary", json={
            "filter_config": {"user_id": user_id, "visible_languages": "en", "only_own_concepts": True},
            "page": 1, "page_size": 20,
        }, headers=headers)
        assert r.status_code == 200, r.text
        items = r.json()["items"]
        concept = client.get(f"/api/v1/concepts/{cid}", headers=headers)
        assert concept.status_code == 200, concept.text
        return [i["image_url"] for i in items if i["concept_id"] == cid], concept.json()["image_url"]

    assert image_urls() == ([f"/assets/{cid}/{NEW}.webp?v=200"], f"/assets/{cid}/{NEW}.webp?v=200")
    admin_puts_first(OLD)
    assert image_urls() == ([f"/assets/{cid}.webp?v=100"], f"/assets/{cid}.webp?v=100")


@pytest.mark.usefixtures("two_image_models")
def test_deleting_the_image_removes_every_version(client, assets):
    with Session(engine) as session:
        user = make_user(session)
        headers = bearer(user)
        user_id = user.id
    cid = _concept_with_legacy_image(assets, user_id=user_id)
    save_concept_image(cid, b"new", model=NEW)

    r = client.delete(f"/api/v1/concept-image/{cid}", headers=headers)
    assert r.status_code == 200, r.text
    assert not (assets / f"{cid}.webp").exists()
    assert not (assets / str(cid)).exists()
    with Session(engine) as session:
        assert session.exec(select(ConceptImage)).all() == []
        assert session.get(Concept, cid).image_mtime is None


@pytest.mark.usefixtures("two_image_models")
def test_prefill_reruns_community_cards_but_keeps_a_learners_image(assets):
    """Cards lacking the current model's version are candidates, except a learner's card with any
    image (it may be their own photo); an admin's (community) card is rerun with the new model."""
    with Session(engine) as session:
        learner, admin = make_user(session), make_user(session, is_admin=True)
        script_id = learn_in(session, learner)
        no_image, learner_old, current = (
            make_card(session, user_id=learner.id, term=t, script_id=script_id).lemma.concept_id
            for t in ("a", "b", "c")
        )
        community_old = make_card(session, user_id=admin.id, term="d", script_id=script_id).lemma.concept_id
        session.add(ConceptImage(concept_id=learner_old, model=OLD, asset_path="/assets/x.webp", mtime=1))
        session.add(ConceptImage(concept_id=current, model=NEW, asset_path="/assets/y.webp", mtime=1))
        session.add(ConceptImage(concept_id=community_old, model=OLD, asset_path="/assets/z.webp", mtime=1))
        session.commit()
        rows = image_candidates(session, CardsFilter())
    assert sorted(cid for cid, _term in rows) == sorted([no_image, community_old])
