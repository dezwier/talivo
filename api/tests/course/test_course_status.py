"""`GET /course/status`: whether a pair has a course for the learner, without pinning anything."""
from factories import bearer
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import UserCourse
from app.services.course_service.read import MIN_CARDS_FOR_COURSE
from tests.course.test_course_api import PARAMS, _card, _setup


def _status(client, headers, params=PARAMS):
    response = client.get("/api/v1/course/status", params=params, headers=headers)
    assert response.status_code == 200
    return response.json()


def _pins():
    with Session(engine) as session:
        return session.exec(select(UserCourse)).all()


def test_no_cards_no_course(client):
    with Session(engine) as session:
        headers = bearer(_setup(session))
    assert _status(client, headers) == {"has_course": False, "new_generation": None}
    assert _pins() == []


def test_only_cards_not_made_yet_is_no_course(client):
    with Session(engine) as session:
        user = _setup(session)
        _card(session, "a.b.c", 1, content=None)
        headers = bearer(user)
    assert _status(client, headers) == {"has_course": False, "new_generation": None}
    assert _pins() == []


def test_twenty_written_cards_are_a_course_and_nothing_is_pinned(client):
    with Session(engine) as session:
        user = _setup(session)
        _card(session, "a.b.c", 1, content=None)
        for step in range(2, MIN_CARDS_FOR_COURSE + 1):  # 19 written cards: not yet
            _card(session, f"a.b.s{step}", step)
        headers = bearer(user)
    assert _status(client, headers) == {"has_course": False, "new_generation": None}
    with Session(engine) as session:
        _card(session, "a.b.last", MIN_CARDS_FOR_COURSE + 1)
    assert MIN_CARDS_FOR_COURSE == 20
    assert _status(client, headers) == {"has_course": True, "new_generation": None}
    assert _pins() == [], "a status check must not pin a generation"
    # Another pair: none.
    assert _status(client, headers, {"native_language": "en", "learning_language": "de"}) == {"has_course": False, "new_generation": None}


def test_a_pinned_learner_follows_their_generation(client):
    with Session(engine) as session:
        user = _setup(session)
        _card(session, "a.b.c", 1, content=None, generation=1)
        _card(session, "a.b.d", 1, generation=2)
        session.add(UserCourse(user_id=user.id, native_language_code="en", learning_language_code="it", generation=1))
        session.commit()
        headers = bearer(user)
    assert _status(client, headers) == {"has_course": False, "new_generation": None}, "their generation has no made card"
    assert len(_pins()) == 1


def test_needs_a_signed_in_user(client):
    assert client.get("/api/v1/course/status", params=PARAMS).status_code in (401, 403)
