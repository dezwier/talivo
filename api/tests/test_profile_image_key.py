"""Profile photos are stored per user (assets/users/<id>-<random>.webp), never under the username."""
import io

from factories import make_user
from PIL import Image
from sqlmodel import Session

from app.core.database import engine
from app.services.auth_service.profile import apply_profile_image
from app.services.image_service.service import get_image_path_from_url


def _photo() -> bytes:
    buf = io.BytesIO()
    Image.new("RGB", (40, 30), "green").save(buf, format="PNG")
    return buf.getvalue()


def test_profile_photo_key_is_the_user_not_the_username(client):
    """Usernames change and are taken over: whoever took a freed name overwrote the old owner's
    photo; and a username is not a safe file name."""
    with Session(engine) as session:
        first = make_user(session, prefix="rex")
        second = make_user(session, prefix="evil")
        second.username = "../outside"
        session.add(second)
        session.commit()
        ids = (first.id, second.id)
        urls = [apply_profile_image(session, user, _photo()).user.image_url for user in (first, second)]

    assert urls[0] != urls[1]
    for user_id, url in zip(ids, urls):
        assert ".." not in url and "rex" not in url
        assert url.split("/")[-1].startswith(f"{user_id}-")
        assert get_image_path_from_url(url).is_file()
