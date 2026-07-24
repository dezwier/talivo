"""Concept image URL and overwrite behaviour."""
import time
from unittest.mock import MagicMock, patch

from app.core import config
from app.services.image_service import (
    concept_image_write_confirmed,
    get_concept_image_url,
    get_image_path_from_url,
    persist_concept_image,
    publish_concept_image_to_web_api,
    save_concept_image,
)
from app.utils.assets_utils import reset_assets_directory_cache


def test_concept_image_overwrite_and_url_cache_bust(tmp_path, monkeypatch):
    assets_root = tmp_path / "assets"
    monkeypatch.setenv("ASSETS_PATH", str(assets_root))
    reset_assets_directory_cache()
    monkeypatch.setattr(config.settings, "assets_path", str(assets_root))

    save_concept_image(42, b"first-image")
    url1 = get_concept_image_url(42)
    assert url1 is not None
    assert url1.startswith("/assets/42.jpg?v=")

    path = get_image_path_from_url(url1)
    assert path is not None
    assert path.read_bytes() == b"first-image"

    time.sleep(1.05)
    save_concept_image(42, b"second-image")
    url2 = get_concept_image_url(42)
    assert url2 is not None
    assert url2 != url1
    assert path.read_bytes() == b"second-image"


def test_publish_concept_image_to_web_api_posts_with_api_key(tmp_path, monkeypatch):
    monkeypatch.setattr(config.settings, "assets_publish_base_url", "https://api.example.com")
    monkeypatch.setattr(config.settings, "api_client_secret", "secret-key")
    monkeypatch.setattr(config.settings, "assets_publish_secret", "publish-secret")

    mock_resp = MagicMock()
    mock_resp.raise_for_status = MagicMock()
    with patch("app.services.image_service.requests.post", return_value=mock_resp) as post:
        publish_concept_image_to_web_api(99, b"jpeg-bytes")

    post.assert_called_once()
    args, kwargs = post.call_args
    assert args[0] == "https://api.example.com/api/v1/concept-image/upload/99"
    assert kwargs["headers"]["X-API-Key"] == "secret-key"
    assert kwargs["headers"]["X-Assets-Publish-Key"] == "publish-secret"
    assert kwargs["files"]["file"][0] == "99.jpg"
    assert kwargs["files"]["file"][1] == b"jpeg-bytes"


def test_persist_concept_image_publish_only_when_local_not_writable(tmp_path, monkeypatch):
    monkeypatch.setattr(config.settings, "assets_path", str(tmp_path / "missing" / "assets"))
    monkeypatch.setattr(
        config.settings, "assets_publish_base_url", "https://api.example.com"
    )
    monkeypatch.setattr(config.settings, "assets_publish_secret", "publish-secret")
    reset_assets_directory_cache()

    mock_resp = MagicMock()
    mock_resp.raise_for_status = MagicMock()
    head_ok = MagicMock(status_code=200)
    with patch("app.services.image_service.requests.post", return_value=mock_resp) as post, patch(
        "app.services.image_service.requests.head", return_value=head_ok
    ):
        persist_concept_image(77, b"published")
        post.assert_called_once()
        assert concept_image_write_confirmed(77) is True


def test_persist_concept_image_saves_locally_when_no_publish_url(tmp_path, monkeypatch):
    assets_root = tmp_path / "assets"
    monkeypatch.setenv("ASSETS_PATH", str(assets_root))
    reset_assets_directory_cache()
    monkeypatch.setattr(config.settings, "assets_path", str(assets_root))
    monkeypatch.setattr(config.settings, "assets_publish_base_url", "")

    persist_concept_image(55, b"local-only")
    path = assets_root / "55.jpg"
    assert path.exists()
    assert path.read_bytes() == b"local-only"
    assert concept_image_write_confirmed(55) is True


def test_concept_image_served_to_apps_checks_web_when_publish_url_set(monkeypatch):
    monkeypatch.setattr(config.settings, "assets_publish_base_url", "https://api.example.com")
    head_missing = MagicMock(status_code=404)
    head_ok = MagicMock(status_code=200)
    with patch(
        "app.services.image_service.requests.head",
        side_effect=[head_missing, head_ok],
    ):
        assert concept_image_write_confirmed(12) is False
        assert concept_image_write_confirmed(12) is True
