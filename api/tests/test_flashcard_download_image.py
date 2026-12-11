"""Flashcard export image loading tests."""

from unittest.mock import MagicMock, patch

from sqlmodel import Session

from app.core import config
from app.core.database import engine
from app.models.models import Concept
from app.services.flashcard_service.service import download_image
from app.services.image_service.service import get_concept_image_url, save_concept_image
from app.utils.assets_utils import reset_assets_directory_cache


def test_download_image_resolves_cache_busted_assets_url(tmp_path, monkeypatch):
    assets_root = tmp_path / "assets"
    monkeypatch.setenv("ASSETS_PATH", str(assets_root))
    reset_assets_directory_cache()
    monkeypatch.setattr(config.settings, "assets_path", str(assets_root))

    with Session(engine) as session:
        concept = Concept(term="photo")
        session.add(concept)
        session.commit()
        cid = concept.id
    save_concept_image(cid, b"jpeg-bytes")
    url = get_concept_image_url(cid)
    assert url is not None
    assert "?v=" in url

    result = download_image(url)
    assert result is not None
    assert result.getvalue() == b"jpeg-bytes"


def test_download_image_fetches_from_publish_base_when_local_missing(monkeypatch):
    monkeypatch.setattr(config.settings, "assets_path", "/nonexistent/assets")
    monkeypatch.setattr(
        config.settings, "assets_publish_base_url", "https://api.example.com"
    )
    reset_assets_directory_cache()

    mock_resp = MagicMock(status_code=200, content=b"remote-jpeg")
    with patch("app.services.flashcard_service.service.requests.get", return_value=mock_resp) as get:
        result = download_image("/assets/99.jpg?v=123")

    assert result is not None
    assert result.getvalue() == b"remote-jpeg"
    get.assert_called_once_with("https://api.example.com/assets/99.jpg", timeout=10)
