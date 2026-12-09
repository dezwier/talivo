"""Concept images on the shared WebP standard, and the backfill of stored JPEGs."""
import io
from datetime import UTC, datetime
from unittest.mock import patch

from PIL import Image

from app.services import image_webp_backfill


def _jpeg(size=(1200, 900)) -> bytes:
    out = io.BytesIO()
    Image.new("RGB", size, (200, 30, 30)).save(out, "JPEG")
    return out.getvalue()


def _at(day: int) -> datetime:
    return datetime(2026, 1, day, tzinfo=UTC)


def test_plan_converts_what_has_no_newer_webp():
    todo = image_webp_backfill.plan([
        ("assets/1.jpg", _at(1)),
        ("assets/2.jpg", _at(1)), ("assets/2.webp", _at(2)),  # done
        ("assets/3.jpg", _at(3)), ("assets/3.webp", _at(2)),  # re-uploaded as JPEG since
        ("assets/users/ann.jpg", _at(1)),
        ("assets/report-screenshots/x.png", _at(1)),
        ("assets/311ed3c0.jpg", _at(1)),
        ("assets/4.webp", _at(1)),
    ])
    assert todo.convert == ["assets/1.jpg", "assets/3.jpg"]
    assert todo.done == ["assets/2.jpg"]
    # Old profile photos are not converted: profiles have shared avatars now.
    assert todo.skipped == ["assets/users/ann.jpg", "assets/report-screenshots/x.png", "assets/311ed3c0.jpg"]


class _Store:
    def __init__(self, files):
        self.files = dict(files)

    def list(self, prefix):
        return [(k, _at(1)) for k in sorted(self.files) if k.startswith(prefix)]

    def get(self, key):
        return self.files.get(key)

    def put(self, key, data, content_type=None):
        self.files[key] = data
        return key

    def exists(self, key):
        return key in self.files

    def delete(self, key):
        return self.files.pop(key, None) is not None


def _run(store, **kwargs):
    with patch("app.services.object_storage.media_store", return_value=store), patch(
        "app.services.object_storage.object_storage_enabled", return_value=True
    ):
        return image_webp_backfill.run(**{"dry_run": False, "delete_old": False,
                                          "workers": 2, **kwargs})


def test_backfill_converts_and_keeps_originals():
    store = _Store({"assets/5.jpg": _jpeg(), "assets/users/ann.jpg": _jpeg((150, 150)),
                    "assets/audio/1.mp3": b"mp3"})

    dry = _run(store, dry_run=True)
    assert dry["to_convert"] == 1 and "assets/5.webp" not in store.files

    stats = _run(store)
    assert stats["converted"] == 1 and stats["failed"] == []
    assert Image.open(io.BytesIO(store.files["assets/5.webp"])).format == "WEBP"
    assert Image.open(io.BytesIO(store.files["assets/5.webp"])).size == (1200, 900)
    assert "assets/5.jpg" in store.files  # shipped builds may still fetch it from the CDN
    assert "assets/users/ann.webp" not in store.files

    again = _run(store, delete_old=True)
    assert again["to_convert"] == 0 and again["originals_deleted"] == 1
    assert "assets/5.jpg" not in store.files and "assets/5.webp" in store.files


def test_uploaded_concept_image_is_a_square_webp_at_most_1024():
    from app.services.image_service.service import process_uploaded_image

    image = Image.open(io.BytesIO(process_uploaded_image(_jpeg((3000, 2000)))))
    assert (image.format, image.size) == ("WEBP", (1024, 1024))
