"""A newer generation of a learner's course: when it is offered, starting it, moving without progress."""
import pytest
from factories import bearer
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import UserCourse, UserTheoryCard
from app.services.course_service.new_generation import MIN_CARDS_FOR_COURSE
from tests.course.test_course_api import CONTENT, PARAMS, _card, _deck, _setup

N = MIN_CARDS_FOR_COURSE


def _generation(session, generation, *, a1=N, a2=0, missing_a1=0, missing_a2=0):
    """Written cards of A1 and A2, then planned ones; the written cards."""
    out, step = [], 0
    for cefr, written, missing in (("A1", a1, missing_a1), ("A2", a2, missing_a2)):
        for i in range(written + missing):
            step += 1
            card = _card(session, f"a.{cefr.lower()}.s{i}", step, cefr=cefr, generation=generation,
                         content=CONTENT if i < written else None)
            if i < written:
                out.append(card)
    return out


def _pin(session, user, generation=1):
    session.add(UserCourse(user_id=user.id, native_language_code="en", learning_language_code="it",
                           generation=generation))
    session.commit()


def _offered(client, headers):
    return client.get("/api/v1/course/status", params=PARAMS, headers=headers).json()["new_generation"]


def _board(client, headers):
    return client.get("/api/v1/course", params=PARAMS, headers=headers).json()


def _start(client, headers, **params):
    return client.delete("/api/v1/course/progress", params={**PARAMS, **params}, headers=headers).status_code


def _decks():
    with Session(engine) as session:
        return len(session.exec(select(UserTheoryCard)).all())


@pytest.fixture
def learner():
    """A learner with an A1 card of generation 1 in their deck."""
    with Session(engine) as session:
        user = _setup(session)
        cards = _generation(session, 1, a2=2)
        _pin(session, user)
        _deck(session, user.id, cards[0])
        return user.id, cards[-1].id, bearer(user)


def test_a_ready_generation_is_offered_and_started(client, learner):
    _, _, headers = learner
    assert _offered(client, headers) is None
    with Session(engine) as session:
        _generation(session, 2, missing_a2=3)  # A2 is not reached: it may still be written
    assert _offered(client, headers) == 2
    assert _board(client, headers)["generation"] == 1  # their choice
    assert _start(client, headers, start_new=True) == 204
    body = _board(client, headers)
    assert body["generation"] == 2 and not any(s["in_deck"] for s in body["steps"])
    assert _offered(client, headers) is None


@pytest.mark.parametrize("cards", [{"a1": N, "missing_a1": 1}, {"a1": N - 1}, {"a1": 0, "a2": N}])
def test_a_generation_not_ready_is_not_offered(client, learner, cards):
    _, _, headers = learner
    with Session(engine) as session:
        _generation(session, 2, **cards)
    assert _offered(client, headers) is None
    assert _start(client, headers, start_new=True) == 409
    assert _decks() == 1, "nothing is reset when there is no new course to start"
    assert _start(client, headers) == 204  # a plain reset: their own course again
    assert _board(client, headers)["generation"] == 1 and _decks() == 0


def test_every_level_with_cards_of_the_learner_must_be_written(client, learner):
    user_id, a2_card, headers = learner
    with Session(engine) as session:
        _generation(session, 2, a2=2, missing_a2=1)
    assert _offered(client, headers) == 2
    with Session(engine) as session:
        session.add(UserTheoryCard(user_id=user_id, theory_card_id=a2_card, leitner_bin=1))
        session.commit()
    assert _offered(client, headers) is None


def test_the_newest_ready_generation_is_offered(client, learner):
    _, _, headers = learner
    with Session(engine) as session:
        _generation(session, 2)
        _generation(session, 3, missing_a1=1)
    assert _offered(client, headers) == 2


def test_a_plain_reset_starts_the_ready_generation(client, learner):
    _, _, headers = learner
    with Session(engine) as session:
        _generation(session, 2)
    assert _start(client, headers) == 204
    assert _board(client, headers)["generation"] == 2


def test_without_progress_the_learner_moves_by_themselves(client):
    with Session(engine) as session:
        user = _setup(session)
        _generation(session, 1, a1=1)  # too small for a course
        _generation(session, 2)
        _pin(session, user)
        headers = bearer(user)
    status = client.get("/api/v1/course/status", params=PARAMS, headers=headers).json()
    assert status == {"has_course": True, "new_generation": None}
    with Session(engine) as session:
        assert session.exec(select(UserCourse)).one().generation == 1, "a status check moves nobody"
    assert _board(client, headers)["generation"] == 2
    with Session(engine) as session:
        assert session.exec(select(UserCourse)).one().generation == 2


def test_a_new_learner_starts_on_the_ready_generation(client):
    with Session(engine) as session:
        user = _setup(session)
        _generation(session, 1)
        _generation(session, 2, a1=1, missing_a1=N)
        headers = bearer(user)
    assert _board(client, headers)["generation"] == 1
