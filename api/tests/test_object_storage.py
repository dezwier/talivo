"""Public asset URLs and R2-only media (disk when R2 is unset)."""
from datetime import datetime, timezone
from unittest.mock import MagicMock, patch

from sqlmodel import Session, select

from app.core import config
from app.core.database import engine
from app.models.models import Concept, ConceptImage, Language, Lemma
from app.services.ai_model_service import current_model
from app.services.image_service.service import (
    get_concept_image_url,
    get_image_path_from_url,
    persist_concept_image,
    save_concept_image,
)
from app.services.image_service.versions import version_asset_path
from app.services.lemma_service.audio_clips import clip_bytes, clip_url, store_clip, text_key
from app.services.object_storage import public_asset_url
from app.utils.assets_utils import reset_assets_directory_cache


def _concept(term: str = "picture") -> int:
    with Session(engine) as session:
        concept = Concept(term=term)
        session.add(concept)
        session.commit()
        return concept.id


def test_public_asset_url_relative_when_base_unset(monkeypatch):
    monkeypatch.setattr(config.settings, "media_public_url", "")
    assert public_asset_url("/assets/42.jpg") == "/assets/42.jpg"
    assert public_asset_url("/assets/42.jpg", version=9) == "/assets/42.jpg?v=9"


def test_public_asset_url_prefixes_cdn_origin(monkeypatch):
    monkeypatch.setattr(config.settings, "media_public_url", "https://media.example.com/")
    assert public_asset_url("/assets/42.jpg") == "https://media.example.com/assets/42.jpg"
    assert (
        public_asset_url("/assets/42.jpg", version=11)
        == "https://media.example.com/assets/42.jpg?v=11"
    )
    assert (
        public_asset_url("https://media.example.com/assets/42.jpg")
        == "https://media.example.com/assets/42.jpg"
    )


def test_get_concept_image_url_prefixes_assets_base_url(tmp_path, monkeypatch):
    assets_root = tmp_path / "assets"
    monkeypatch.setenv("ASSETS_PATH", str(assets_root))
    reset_assets_directory_cache()
    monkeypatch.setattr(config.settings, "assets_path", str(assets_root))
    monkeypatch.setattr(config.settings, "media_public_url", "https://media.example.com")
    monkeypatch.setattr(config.settings, "media_bucket", "")

    cid = _concept()
    save_concept_image(cid, b"bytes")
    url = get_concept_image_url(cid)
    assert url is not None
    assert url.startswith(f"https://media.example.com{version_asset_path(cid, current_model('image'))}?v=")
    path = get_image_path_from_url(url)
    assert path is not None
    assert path.read_bytes() == b"bytes"


def test_save_concept_image_puts_when_object_storage_configured(tmp_path, monkeypatch):
    assets_root = tmp_path / "assets"
    monkeypatch.setenv("ASSETS_PATH", str(assets_root))
    reset_assets_directory_cache()
    monkeypatch.setattr(config.settings, "assets_path", str(assets_root))
    monkeypatch.setattr(config.settings, "media_bucket", "media")
    monkeypatch.setattr(config.settings, "media_access_key_id", "id")
    monkeypatch.setattr(config.settings, "media_secret_access_key", "secret")

    cid = _concept()
    with patch("app.services.image_service.versions.put_public_bytes") as put:
        save_concept_image(cid, b"jpeg", model="gpt-image-1")
        put.assert_called_once_with(f"/assets/{cid}/gpt-image-1.webp", b"jpeg", "image/webp")
    assert not (assets_root / str(cid)).exists()


def test_save_concept_image_skips_upload_when_storage_unset(tmp_path, monkeypatch):
    assets_root = tmp_path / "assets"
    monkeypatch.setenv("ASSETS_PATH", str(assets_root))
    reset_assets_directory_cache()
    monkeypatch.setattr(config.settings, "assets_path", str(assets_root))
    monkeypatch.setattr(config.settings, "media_bucket", "")
    monkeypatch.setattr(config.settings, "media_access_key_id", "")
    monkeypatch.setattr(config.settings, "media_secret_access_key", "")

    cid = _concept()
    with patch("app.services.image_service.versions.put_public_bytes") as put:
        save_concept_image(cid, b"jpeg", model="gpt-image-1")
        put.assert_not_called()
    assert (assets_root / str(cid) / "gpt-image-1.webp").read_bytes() == b"jpeg"


def _lemma() -> int:
    with Session(engine) as session:
        if session.get(Language, "en") is None:
            session.add(Language(code="en", name="English"))
        concept = Concept(term="sound")
        session.add(concept)
        session.flush()
        lemma = Lemma(concept_id=concept.id, language_code="en", entry_kind="word")
        session.add(lemma)
        session.commit()
        return lemma.id


def test_lemma_audio_clip_goes_to_r2_when_object_storage_configured(tmp_path, monkeypatch):
    assets_root = tmp_path / "assets"
    monkeypatch.setenv("ASSETS_PATH", str(assets_root))
    reset_assets_directory_cache()
    monkeypatch.setattr(config.settings, "assets_path", str(assets_root))
    monkeypatch.setattr(config.settings, "media_public_url", "https://media.example.com")
    monkeypatch.setattr(config.settings, "media_bucket", "media")
    monkeypatch.setattr(config.settings, "media_access_key_id", "id")
    monkeypatch.setattr(config.settings, "media_secret_access_key", "secret")

    lid = _lemma()
    path = f"/assets/audio/{lid}/{text_key('hello')}.mp3"
    with Session(engine) as session, patch(
        "app.services.lemma_service.audio_clips.put_public_bytes"
    ) as put, patch(
        "app.services.lemma_service.audio_clips.get_object_bytes", return_value=b"mp3"
    ) as get:
        clip = store_clip(session, lid, "hello", b"mp3")
        session.commit()
        put.assert_called_once_with(path, b"mp3", "audio/mpeg")
        assert clip_url(clip) == f"https://media.example.com{path}?v={clip.mtime}"
        assert clip_bytes(clip) == b"mp3"
        get.assert_called_once_with(path)
        assert session.get(Lemma, lid).audio_mtime == clip.mtime
    assert not (assets_root / "audio").exists()


def test_lemma_audio_clip_goes_to_disk_when_storage_unset(tmp_path, monkeypatch):
    assets_root = tmp_path / "assets"
    monkeypatch.setenv("ASSETS_PATH", str(assets_root))
    reset_assets_directory_cache()
    monkeypatch.setattr(config.settings, "assets_path", str(assets_root))
    monkeypatch.setattr(config.settings, "media_public_url", "")

    lid = _lemma()
    with Session(engine) as session, patch("app.services.object_storage.put_public_bytes") as put:
        clip = store_clip(session, lid, "hello", b"mp3")
        session.commit()
        put.assert_not_called()
        assert clip_url(clip).startswith(f"/assets/audio/{lid}/{text_key('hello')}.mp3?v=")
        assert clip_bytes(clip) == b"mp3"
    assert (assets_root / "audio" / str(lid) / f"{text_key('hello')}.mp3").read_bytes() == b"mp3"


def test_concept_image_url_uses_the_versions_path_and_mtime_when_r2_configured(monkeypatch):
    monkeypatch.setattr(config.settings, "media_public_url", "https://media.example.com")
    monkeypatch.setattr(config.settings, "media_bucket", "media")
    monkeypatch.setattr(config.settings, "media_access_key_id", "id")
    monkeypatch.setattr(config.settings, "media_secret_access_key", "secret")
    cid = _concept()
    assert get_concept_image_url(cid) is None
    with Session(engine) as session:
        session.add(ConceptImage(concept_id=cid, model="gpt-5-mini", asset_path=f"/assets/{cid}.webp", mtime=99))
        session.commit()
    assert get_concept_image_url(cid) == f"https://media.example.com/assets/{cid}.webp?v=99"


def test_has_images_filter_sql_when_r2_configured(monkeypatch):
    monkeypatch.setattr(config.settings, "media_bucket", "media")
    monkeypatch.setattr(config.settings, "media_access_key_id", "id")
    monkeypatch.setattr(config.settings, "media_secret_access_key", "secret")
    from sqlmodel import select

    from app.models.models import Concept
    from app.services.filter_service.queries import apply_has_images_filter

    compiled = str(apply_has_images_filter(select(Concept), 1))
    assert "image_mtime" in compiled


def _enable_r2(monkeypatch, *, base_url: str = "https://media.example.com") -> None:
    monkeypatch.setattr(config.settings, "media_public_url", base_url)
    monkeypatch.setattr(config.settings, "media_bucket", "media")
    monkeypatch.setattr(config.settings, "media_access_key_id", "id")
    monkeypatch.setattr(config.settings, "media_secret_access_key", "secret")


def test_has_audio_filter_sql_when_r2_configured(monkeypatch):
    _enable_r2(monkeypatch)
    from app.services.filter_service.queries import apply_has_audio_filter

    compiled = str(apply_has_audio_filter(select(Concept), 1, ["en"]))
    assert "audio_mtime" in compiled


def test_save_concept_image_stamps_image_mtime(monkeypatch):
    cid = _concept("stamp-me")
    _enable_r2(monkeypatch)
    with patch("app.services.image_service.versions.put_public_bytes"):
        save_concept_image(cid, b"jpeg")
    with Session(engine) as session:
        row = session.get(Concept, cid)
        assert row is not None
        assert row.image_mtime is not None
        assert get_concept_image_url(cid).endswith(
            f"{version_asset_path(cid, current_model('image'))}?v={row.image_mtime}"
        )


def test_persist_concept_image_puts_r2_skips_web_publish(monkeypatch):
    _enable_r2(monkeypatch)
    monkeypatch.setattr(
        config.settings, "assets_publish_base_url", "https://api.example.com"
    )
    cid = _concept()
    with patch("app.services.image_service.versions.put_public_bytes") as put, patch(
        "app.services.image_service.service.publish_concept_image_to_web_api"
    ) as publish:
        persist_concept_image(cid, b"jpeg", model="gpt-image-1")
        put.assert_called_once_with(f"/assets/{cid}/gpt-image-1.webp", b"jpeg", "image/webp")
        publish.assert_not_called()


def test_backfill_stamps_null_mtimes_only(monkeypatch):
    with Session(engine) as session:
        if session.exec(select(Language).where(Language.code == "en")).first() is None:
            session.add(Language(code="en", name="English (British)"))
            session.commit()
        c1 = Concept(term="needs-stamp")
        c2 = Concept(term="already-stamped")
        session.add(c1)
        session.add(c2)
        session.commit()
        session.refresh(c1)
        session.refresh(c2)
        c2.image_mtime = 111
        l1 = Lemma(concept_id=c1.id, language_code="en", entry_kind="sentence")
        l2 = Lemma(
            concept_id=c2.id, language_code="en", entry_kind="sentence", audio_mtime=222
        )
        session.add(c2)
        session.add(l1)
        session.add(l2)
        session.commit()
        session.refresh(l1)
        session.refresh(l2)
        ids = (c1.id, c2.id, l1.id, l2.id)
    _enable_r2(monkeypatch)
    listings = [
        (f"assets/{ids[0]}.jpg", datetime(2024, 1, 2, tzinfo=timezone.utc)),
        (f"assets/{ids[1]}.jpg", datetime(2024, 6, 1, tzinfo=timezone.utc)),
        (f"assets/audio/{ids[2]}.mp3", datetime(2024, 1, 3, tzinfo=timezone.utc)),
        (f"assets/audio/{ids[3]}.mp3", datetime(2024, 6, 2, tzinfo=timezone.utc)),
    ]
    with patch(
        "app.services.media_backfill.iter_object_listings", return_value=listings
    ):
        from app.services.media_backfill import backfill_media_mtimes

        stats = backfill_media_mtimes()
    assert stats["concepts_stamped"] == 1
    assert stats["lemmas_stamped"] == 1
    with Session(engine) as session:
        assert session.get(Concept, ids[0]).image_mtime == int(
            datetime(2024, 1, 2, tzinfo=timezone.utc).timestamp()
        )
        assert session.get(Concept, ids[1]).image_mtime == 111
        assert session.get(Lemma, ids[2]).audio_mtime == int(
            datetime(2024, 1, 3, tzinfo=timezone.utc).timestamp()
        )
        assert session.get(Lemma, ids[3]).audio_mtime == 222


def test_backfill_skips_listing_when_no_null_mtimes(monkeypatch):
    _enable_r2(monkeypatch)
    with patch("app.services.media_backfill._any_null_mtime", return_value=False):
        with patch("app.services.media_backfill.iter_object_listings") as listing:
            from app.services.media_backfill import backfill_media_mtimes

            stats = backfill_media_mtimes()
    listing.assert_not_called()
    assert stats.get("skipped") is True
    assert stats.get("reason") == "no_null_mtimes"


def test_assets_served_from_bucket_without_public_url(monkeypatch):
    """Staging's bucket has no public origin: the API serves /assets/... from it."""
    from fastapi.testclient import TestClient
    from lfd_media import MediaStore

    from app.core.app_factory import create_app

    monkeypatch.setattr(config.settings, "media_public_url", "")
    monkeypatch.setattr(config.settings, "media_bucket", "media")
    monkeypatch.setattr(config.settings, "media_access_key_id", "id")
    monkeypatch.setattr(config.settings, "media_secret_access_key", "secret")
    stored = {"assets/42.jpg": b"jpeg"}
    monkeypatch.setattr(MediaStore, "get", lambda self, key: stored.get(key))
    monkeypatch.setattr(MediaStore, "exists", lambda self, key: key in stored)

    client = TestClient(create_app())
    response = client.get("/assets/42.jpg")
    assert response.status_code == 200
    assert response.content == b"jpeg"
    assert response.headers["content-type"] == "image/jpeg"
    assert client.get("/assets/missing.jpg").status_code == 404


def test_old_jpg_links_redirect_to_the_webp(monkeypatch):
    """Links from before the WebP backfill: /assets/<id>.jpg goes to <id>.webp once it exists."""
    from fastapi.testclient import TestClient
    from lfd_media import MediaStore

    from app.core.app_factory import create_app

    monkeypatch.setattr(config.settings, "media_public_url", "")
    monkeypatch.setattr(config.settings, "media_bucket", "media")
    monkeypatch.setattr(config.settings, "media_access_key_id", "id")
    monkeypatch.setattr(config.settings, "media_secret_access_key", "secret")
    stored = {
        "assets/42.webp": b"RIFF....WEBP",
        "assets/users/ann.webp": b"RIFF....WEBP",
        "assets/7.jpg": b"jpeg",
        "assets/report-screenshots/a.png": b"png",
        "assets/report-screenshots/a.webp": b"other",
    }
    monkeypatch.setattr(MediaStore, "get", lambda self, key: stored.get(key))
    monkeypatch.setattr(MediaStore, "exists", lambda self, key: key in stored)

    client = TestClient(create_app(), follow_redirects=False)
    response = client.get("/assets/42.jpg?v=5")
    assert response.status_code == 302
    assert response.headers["location"] == "/assets/42.webp"
    assert client.get("/assets/users/ann.jpg").headers["location"] == "/assets/users/ann.webp"
    assert client.get("/assets/42.webp").content == b"RIFF....WEBP"
    # Not converted yet: the original. Report screenshots keep their format.
    assert client.get("/assets/7.jpg").content == b"jpeg"
    assert client.get("/assets/report-screenshots/a.png").content == b"png"
    assert client.get("/assets/9.jpg").status_code == 404

    monkeypatch.setattr(config.settings, "media_public_url", "https://media.example.com")
    client = TestClient(create_app(), follow_redirects=False)
    assert client.get("/assets/42.jpg").headers["location"] == "https://media.example.com/assets/42.webp"
