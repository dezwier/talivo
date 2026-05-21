"""Concept image URL and overwrite behaviour."""
import time

from app.core import config
from app.services.image_service import (
    get_concept_image_url,
    get_image_path_from_url,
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
