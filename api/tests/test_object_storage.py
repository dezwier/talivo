"""Public asset URLs and optional S3/R2 dual-write."""
from unittest.mock import MagicMock, patch

from app.core import config
from app.services.audio_service import (
    generate_and_store_lemma_audio,
    get_audio_file_path,
    get_lemma_audio_url,
)
from app.services.image_service import get_concept_image_url, get_image_path_from_url, save_concept_image
from app.services.object_storage import public_asset_url
from app.utils.assets_utils import reset_assets_directory_cache


def test_public_asset_url_relative_when_base_unset(monkeypatch):
    monkeypatch.setattr(config.settings, "assets_base_url", "")
    assert public_asset_url("/assets/42.jpg") == "/assets/42.jpg"
    assert public_asset_url("/assets/42.jpg", version=9) == "/assets/42.jpg?v=9"


def test_public_asset_url_prefixes_cdn_origin(monkeypatch):
    monkeypatch.setattr(config.settings, "assets_base_url", "https://media.example.com/")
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
    monkeypatch.setattr(config.settings, "assets_base_url", "https://media.example.com")
    monkeypatch.setattr(config.settings, "aws_s3_bucket", "")

    save_concept_image(42, b"bytes")
    url = get_concept_image_url(42)
    assert url is not None
    assert url.startswith("https://media.example.com/assets/42.jpg?v=")
    path = get_image_path_from_url(url)
    assert path is not None
    assert path.read_bytes() == b"bytes"


def test_save_concept_image_mirrors_when_object_storage_configured(tmp_path, monkeypatch):
    assets_root = tmp_path / "assets"
    monkeypatch.setenv("ASSETS_PATH", str(assets_root))
    reset_assets_directory_cache()
    monkeypatch.setattr(config.settings, "assets_path", str(assets_root))
    monkeypatch.setattr(config.settings, "assets_base_url", "")
    monkeypatch.setattr(config.settings, "aws_s3_bucket", "media")
    monkeypatch.setattr(config.settings, "aws_access_key_id", "id")
    monkeypatch.setattr(config.settings, "aws_secret_access_key", "secret")

    with patch("app.services.image_service.mirror_asset_best_effort") as mirror:
        save_concept_image(7, b"jpeg")
        mirror.assert_called_once_with("/assets/7.jpg", b"jpeg", "image/jpeg")
    assert (assets_root / "7.jpg").read_bytes() == b"jpeg"


def test_save_concept_image_skips_upload_when_storage_unset(tmp_path, monkeypatch):
    assets_root = tmp_path / "assets"
    monkeypatch.setenv("ASSETS_PATH", str(assets_root))
    reset_assets_directory_cache()
    monkeypatch.setattr(config.settings, "assets_path", str(assets_root))
    monkeypatch.setattr(config.settings, "aws_s3_bucket", "")
    monkeypatch.setattr(config.settings, "aws_access_key_id", "")
    monkeypatch.setattr(config.settings, "aws_secret_access_key", "")

    with patch("app.services.object_storage.put_public_bytes") as put:
        save_concept_image(8, b"jpeg")
        put.assert_not_called()
    assert (assets_root / "8.jpg").read_bytes() == b"jpeg"


def test_lemma_audio_url_prefixes_assets_base_url(tmp_path, monkeypatch):
    assets_root = tmp_path / "assets"
    monkeypatch.setenv("ASSETS_PATH", str(assets_root))
    reset_assets_directory_cache()
    monkeypatch.setattr(config.settings, "assets_path", str(assets_root))
    monkeypatch.setattr(config.settings, "assets_base_url", "https://media.example.com")

    path = get_audio_file_path(99)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(b"mp3")
    assert get_lemma_audio_url(99) == "https://media.example.com/assets/audio/99.mp3"


def test_lemma_audio_url_relative_when_base_unset(tmp_path, monkeypatch):
    assets_root = tmp_path / "assets"
    monkeypatch.setenv("ASSETS_PATH", str(assets_root))
    reset_assets_directory_cache()
    monkeypatch.setattr(config.settings, "assets_path", str(assets_root))
    monkeypatch.setattr(config.settings, "assets_base_url", "")

    path = get_audio_file_path(98)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(b"mp3")
    assert get_lemma_audio_url(98) == "/assets/audio/98.mp3"


def test_lemma_audio_mirrors_when_object_storage_configured(tmp_path, monkeypatch):
    assets_root = tmp_path / "assets"
    monkeypatch.setenv("ASSETS_PATH", str(assets_root))
    reset_assets_directory_cache()
    monkeypatch.setattr(config.settings, "assets_path", str(assets_root))
    monkeypatch.setattr(config.settings, "aws_s3_bucket", "media")
    monkeypatch.setattr(config.settings, "aws_access_key_id", "id")
    monkeypatch.setattr(config.settings, "aws_secret_access_key", "secret")

    lemma = MagicMock(id=5, language_code="en")
    with patch(
        "app.services.audio_service.generate_audio_with_google_tts",
        return_value=b"mp3",
    ), patch(
        "app.services.audio_service.language_has_tts_support",
        return_value=True,
    ), patch(
        "app.services.audio_service.get_pronunciation_script_text_for_lemma",
        return_value="hello",
    ), patch("app.services.audio_service.mirror_asset_best_effort") as mirror:
        generate_and_store_lemma_audio(MagicMock(), lemma)
        mirror.assert_called_once_with("/assets/audio/5.mp3", b"mp3", "audio/mpeg")
    assert (assets_root / "audio" / "5.mp3").read_bytes() == b"mp3"


def test_lemma_audio_skips_upload_when_storage_unset(tmp_path, monkeypatch):
    assets_root = tmp_path / "assets"
    monkeypatch.setenv("ASSETS_PATH", str(assets_root))
    reset_assets_directory_cache()
    monkeypatch.setattr(config.settings, "assets_path", str(assets_root))
    monkeypatch.setattr(config.settings, "aws_s3_bucket", "")
    monkeypatch.setattr(config.settings, "aws_access_key_id", "")
    monkeypatch.setattr(config.settings, "aws_secret_access_key", "")

    lemma = MagicMock(id=6, language_code="en")
    with patch(
        "app.services.audio_service.generate_audio_with_google_tts",
        return_value=b"mp3",
    ), patch(
        "app.services.audio_service.language_has_tts_support",
        return_value=True,
    ), patch(
        "app.services.audio_service.get_pronunciation_script_text_for_lemma",
        return_value="hello",
    ), patch("app.services.object_storage.put_public_bytes") as put:
        generate_and_store_lemma_audio(MagicMock(), lemma)
        put.assert_not_called()
    assert (assets_root / "audio" / "6.mp3").read_bytes() == b"mp3"
