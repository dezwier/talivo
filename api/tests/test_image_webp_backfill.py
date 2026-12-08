"""Concept images and avatars on the shared WebP standard, and the backfill of stored JPEGs."""
import io
from datetime import UTC, datetime
from unittest.mock import patch

from factories import make_user
from PIL import Image
from sqlmodel import Session

from app.core.database import engine
from app.models.models import User
from app.services import image_webp_backfill
from app.services.auth_service.profile import apply_profile_image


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
    assert todo.convert == ["assets/1.jpg", "assets/3.jpg", "assets/users/ann.jpg"]
    assert todo.done == ["assets/2.jpg"]
    assert todo.skipped == ["assets/report-screenshots/x.png", "assets/311ed3c0.jpg"]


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
        return image_webp_backfill.run(**{"dry_run": False, "objects_only": False, "delete_old": False,
                                          "workers": 2, **kwargs})


def test_backfill_converts_points_users_at_the_webp_and_keeps_originals():
    user = make_user(prefix="avatar")
    name, user_id = user.username, user.id
    with Session(engine) as session:
        row = session.get(User, user_id)
        row.image_url = f"/assets/users/{name}.jpg"
        session.add(row)
        session.commit()
    store = _Store({"assets/5.jpg": _jpeg(), f"assets/users/{name}.jpg": _jpeg((150, 150)),
                    "assets/audio/1.mp3": b"mp3"})

    dry = _run(store, dry_run=True)
    assert dry["to_convert"] == 2 and "assets/5.webp" not in store.files

    stats = _run(store)
    assert stats["converted"] == 2 and stats["failed"] == []
    assert Image.open(io.BytesIO(store.files["assets/5.webp"])).format == "WEBP"
    assert Image.open(io.BytesIO(store.files["assets/5.webp"])).size == (1200, 900)
    assert "assets/5.jpg" in store.files  # shipped builds may still fetch it from the CDN
    with Session(engine) as session:
        assert session.get(User, user_id).image_url == f"/assets/users/{name}.webp"

    again = _run(store, delete_old=True)
    assert again["to_convert"] == 0 and again["originals_deleted"] == 2
    assert "assets/5.jpg" not in store.files and "assets/5.webp" in store.files


def test_profile_image_is_a_square_webp():
    with Session(engine) as session:
        user = make_user(session, prefix="profile")
        with patch("app.services.auth_service.profile.save_user_image") as save:
            apply_profile_image(session, user, _jpeg())
        name, stored = save.call_args.args
        assert Image.open(io.BytesIO(stored)).format == "WEBP"
        assert Image.open(io.BytesIO(stored)).size == (512, 512)
        assert name.startswith(f"{user.id}-")  # per user, not per username (test_profile_image_key)
        assert user.image_url == f"/assets/users/{name}.webp"


def test_uploaded_concept_image_is_a_square_webp_at_most_1024():
    from app.services.image_service.service import process_uploaded_image

    image = Image.open(io.BytesIO(process_uploaded_image(_jpeg((3000, 2000)))))
    assert (image.format, image.size) == ("WEBP", (1024, 1024))
