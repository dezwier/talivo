"""The Course API: the board, one card, a review set, and the generation pin."""
from datetime import datetime, timedelta

from factories import bearer, ensure_lang, make_user
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import TheoryCard, TheoryQuestion, UserCourse, UserTheoryCard
from app.services.course_service.catalog_store import store_generation
from app.services.platform_config.service import (
    get_leitner_graduation_bin,
    get_leitner_review_bin_8_plus_hours,
    get_leitner_review_intervals_hours,
)
from app.services.subscription_service import grant_legacy_subscription

CONTENT = {
    "title": "Present tense",
    "rule": "Verbs end in -o, -i, -a.",
    "examples": [{"text": "io parlo", "translation": "I speak"}],
}


def _setup(session: Session):
    ensure_lang(session, "en")
    ensure_lang(session, "it")
    return make_user(session)


def _card(session, name, step, *, content=CONTENT, cefr="A1", generation=1, repetition=None):
    card = TheoryCard(
        native_language_code="en", learning_language_code="it", generation=generation, step=step,
        name=name, cefr=cefr, scope="s", example="e", catalog_llm_model="m", content=content,
        repetition=repetition,
        card_llm_model="m" if content is not None else None,
    )
    session.add(card)
    session.commit()
    session.refresh(card)
    return card


def _question(session, card, slug, kind="theory", retired=False):
    q = TheoryQuestion(
        theory_card_id=card.id, slug=slug, type="mcq", kind=kind, prompt=slug,
        payload={"choices": ["a", "b"], "answer": 0}, llm_model="m",
        retired_at=datetime(2026, 1, 1) if retired else None,
    )
    session.add(q)
    session.commit()
    session.refresh(q)
    return q


def _deck(session, user_id, card, bin_=1, due=True, graduated=False, practiced=False):
    now = datetime.utcnow()
    session.add(UserTheoryCard(
        user_id=user_id, theory_card_id=card.id, leitner_bin=bin_,
        next_review_at=now - timedelta(days=1) if due else now + timedelta(days=5),
        graduated_at=now if graduated else None, practiced_at=now if practiced else None,
    ))
    session.commit()


PARAMS = {"native_language": "en", "learning_language": "it"}


def test_board_states(client):
    with Session(engine) as session:
        user = _setup(session)
        _card(session, "verbs.present.regular", 1, content=None)
        _card(session, "verbs.present.irregular", 2, repetition="drill")
        c3 = _card(session, "nouns.gender.basic", 3, repetition="once")
        _deck(session, user.id, c3, bin_=3, graduated=True, practiced=True)
        headers = bearer(user)
    body = client.get("/api/v1/course", params=PARAMS, headers=headers).json()
    assert body["generation"] == 1
    a, b, c = body["steps"]
    assert (a["repetition"], b["repetition"], c["repetition"]) == (None, "drill", "once")
    assert (a["practiced"], b["practiced"], c["practiced"]) == (False, False, True)
    assert (a["has_card"], a["title"], a["in_deck"]) == (False, "regular", False)
    assert (b["has_card"], b["title"], b["in_deck"], b["due"]) == (True, "Present tense", False, False)
    assert b["topic"] == "verbs.present" and b["category"] == "verbs"
    assert (c["in_deck"], c["leitner_bin"], c["due"], c["graduated"]) == (True, 3, True, True)


def test_board_without_a_course(client):
    with Session(engine) as session:
        headers = bearer(_setup(session))
    body = client.get("/api/v1/course", params=PARAMS, headers=headers).json()
    assert body["generation"] is None and body["steps"] == []


def test_board_sends_the_leitner_settings(client):
    with Session(engine) as session:
        headers = bearer(_setup(session))
    body = client.get("/api/v1/course", params=PARAMS, headers=headers).json()
    assert body["graduation_bin"] == get_leitner_graduation_bin()
    assert body["review_intervals_hours"] == get_leitner_review_intervals_hours()
    assert body["review_interval_bin_8_plus_hours"] == get_leitner_review_bin_8_plus_hours()


def test_card_face_first(client):
    with Session(engine) as session:
        user = _setup(session)
        new, old = _card(session, "a.b.c", 1), _card(session, "a.b.d", 2)
        for card in (new, old):
            _question(session, card, "gone", retired=True)
            _question(session, card, "live")
        _deck(session, user.id, old, bin_=1)
        headers, new_id, old_id = bearer(user), new.id, old.id
    first = client.get(f"/api/v1/course/cards/{new_id}", headers=headers).json()
    assert first["face_first"] == "rule" and first["question"]["prompt"] == "live"
    second = client.get(f"/api/v1/course/cards/{old_id}", headers=headers).json()
    assert second["face_first"] == "question" and second["question"]["prompt"] == "live"
    assert second["leitner_bin"] == 1 and second["content"]["title"] == "Present tense"


def test_card_404_when_not_ready(client):
    with Session(engine) as session:
        user = _setup(session)
        empty = _card(session, "a.b.c", 1, content=None)
        _card(session, "a.b.d", 2)
        other = _card(session, "a.b.e", 3, generation=2)
        headers, empty_id, other_id, user_id = bearer(user), empty.id, other.id, user.id
    assert client.get(f"/api/v1/course/cards/{empty_id}", headers=headers).status_code == 404
    assert client.get("/api/v1/course/cards/99999", headers=headers).status_code == 404
    with Session(engine) as session:  # pinned on generation 1: generation 2's card is outside it
        session.add(UserCourse(user_id=user_id, native_language_code="en", learning_language_code="it", generation=1))
        session.commit()
    assert client.get(f"/api/v1/course/cards/{other_id}", headers=headers).status_code == 404


def test_card_has_no_image_url(client):
    with Session(engine) as session:
        user = _setup(session)
        plain = _card(session, "a.b.c", 1)
        plain_id = plain.id
        headers = bearer(user)
    body = client.get(f"/api/v1/course/cards/{plain_id}", headers=headers).json()
    assert "image_url" not in body and "visual" not in body["content"] and body["question"] is None


def test_pin_keeps_generation(client):
    with Session(engine) as session:
        old_user = _setup(session)
        _card(session, "a.b.c", 1)
        old_headers = bearer(old_user)
    assert client.get("/api/v1/course", params=PARAMS, headers=old_headers).json()["generation"] == 1
    with Session(engine) as session:
        store_generation(session, native="en", learning="it", entries=[("a.b.x", "d", "e", "A1", None)], llm_model="m")
        gen2 = session.exec(select(TheoryCard).where(TheoryCard.generation == 2)).one()
        gen2.content = CONTENT
        gen2.card_llm_model = "m"
        session.add(gen2)
        session.commit()
        new_headers = bearer(make_user(session))
    assert client.get("/api/v1/course", params=PARAMS, headers=old_headers).json()["generation"] == 1
    body = client.get("/api/v1/course", params=PARAMS, headers=new_headers).json()
    assert body["generation"] == 2 and len(body["steps"]) == 1


def test_new_learner_is_pinned_to_the_generation_with_cards(client):
    with Session(engine) as session:
        user = _setup(session)
        _card(session, "a.b.c", 1)
        _card(session, "a.b.x", 1, generation=2, content=None)  # planned, not made yet
        headers, user_id = bearer(user), user.id
    with Session(engine) as session:  # stored as SQL NULL, not JSON 'null'
        assert session.exec(
            select(TheoryCard.id).where(TheoryCard.generation == 2, TheoryCard.content.is_(None))
        ).first() is not None
    assert client.get("/api/v1/course", params=PARAMS, headers=headers).json()["generation"] == 1
    with Session(engine) as session:
        assert session.exec(select(UserCourse).where(UserCourse.user_id == user_id)).one().generation == 1


def test_stored_card_over_todays_limits_is_still_shown(client):
    over = {**CONTENT, "rule": "x" * 500}  # far over today's rule limit, still a card's shape
    with Session(engine) as session:
        user = _setup(session)
        big = _card(session, "a.b.big", 1, content=over)
        broken = _card(session, "a.b.broken", 2, content={"title": "no rule, no visual"})
        _deck(session, user.id, big, bin_=1)
        _deck(session, user.id, broken, bin_=1)
        headers, big_id, broken_id = bearer(user), big.id, broken.id
    board = client.get("/api/v1/course", params=PARAMS, headers=headers)
    assert board.status_code == 200, board.text
    steps = {s["id"]: s for s in board.json()["steps"]}
    assert steps[big_id]["has_card"] is True and steps[big_id]["title"] == "Present tense"
    assert steps[broken_id]["has_card"] is False and steps[broken_id]["title"] == "broken"
    card = client.get(f"/api/v1/course/cards/{big_id}", headers=headers)
    assert card.status_code == 200 and card.json()["content"]["rule"] == "x" * 500
    assert client.get(f"/api/v1/course/cards/{broken_id}", headers=headers).status_code == 404
    assert _review(client, headers) == ["a.b.big"]


def _review(client, headers, **body):
    resp = client.post("/api/v1/course/review", json={**PARAMS, **body}, headers=headers)
    assert resp.status_code == 200, resp.text
    return [c["name"] for c in resp.json()]


def test_review_filters(client):
    with Session(engine) as session:
        user = _setup(session)
        c1 = _card(session, "verbs.present.a", 1)
        c2 = _card(session, "verbs.past.b", 2, cefr="A2")
        c3 = _card(session, "nouns.gender.c", 3)
        _card(session, "nouns.gender.nocontent", 4, content=None)
        _deck(session, user.id, c3, bin_=2, due=True)
        _deck(session, user.id, c2, bin_=1, due=False)
        headers, c1_id = bearer(user), c1.id
    assert _review(client, headers) == ["nouns.gender.c", "verbs.present.a", "verbs.past.b"]
    assert _review(client, headers, topic="verbs.past") == ["verbs.past.b"]
    assert _review(client, headers, cefr="A2") == ["verbs.past.b"]
    assert _review(client, headers, due_only=True) == ["nouns.gender.c"]
    assert _review(client, headers, max_n=2) == ["nouns.gender.c", "verbs.present.a"]
    assert _review(client, headers, card_ids=[c1_id]) == ["verbs.present.a"]


def test_due_review_asks_its_cards_in_a_shuffled_order(client, monkeypatch):
    """A review takes the cards longest due, and asks them shuffled, not in course order."""
    import random

    monkeypatch.setattr(random.Random, "shuffle", lambda self, items: items.reverse())
    with Session(engine) as session:
        user = _setup(session)
        now = datetime.utcnow()
        for step, name in enumerate(("a.b.one", "a.b.two", "a.b.three", "a.b.four"), start=1):
            card = _card(session, name, step)
            session.add(UserTheoryCard(
                user_id=user.id, theory_card_id=card.id, leitner_bin=1, next_review_at=now - timedelta(days=10 - step),
            ))
        session.commit()
        headers = bearer(user)
    assert _review(client, headers, due_only=True) == ["a.b.four", "a.b.three", "a.b.two", "a.b.one"]
    assert _review(client, headers, due_only=True, max_n=2) == ["a.b.two", "a.b.one"]


def test_review_card_ids_outside_pin_or_without_content(client):
    with Session(engine) as session:
        user = _setup(session)
        ok = _card(session, "a.b.ok", 1)
        empty = _card(session, "a.b.empty", 2, content=None)
        other = _card(session, "a.b.other", 3, generation=2)
        session.add(UserCourse(user_id=user.id, native_language_code="en", learning_language_code="it", generation=1))
        session.commit()
        headers, ids = bearer(user), [ok.id, empty.id, other.id]
    assert _review(client, headers, card_ids=ids) == ["a.b.ok"]


def test_pin_insert_race_returns_existing_pin(client, monkeypatch):
    from app.services.course_service import pin as pin_module

    with Session(engine) as session:
        user = _setup(session)
        _card(session, "a.b.c", 1)
        user_id = user.id
    real = pin_module._pin
    calls = {"n": 0}

    def racing(session, uid, native, learning):
        calls["n"] += 1
        if calls["n"] == 1:  # the first read sees nothing; another request then inserts its pin
            with Session(engine) as other:
                other.add(UserCourse(user_id=uid, native_language_code=native, learning_language_code=learning, generation=1))
                other.commit()
            return None
        return real(session, uid, native, learning)

    monkeypatch.setattr(pin_module, "_pin", racing)
    with Session(engine) as session:
        assert pin_module.course_generation(session, user_id=user_id, native="en", learning="it") == 1


def test_reset_progress_clears_one_pair_of_one_user(client):
    with Session(engine) as session:
        user, other = _setup(session), make_user(session)
        ensure_lang(session, "fr")
        old = _card(session, "a.b.c", 1)
        new = _card(session, "a.b.c", 1, generation=2)
        fr = TheoryCard(
            native_language_code="en", learning_language_code="fr", generation=1, step=1, name="x.y.z",
            cefr="A1", scope="s", example="e", catalog_llm_model="m", content=CONTENT, card_llm_model="m",
        )
        session.add(fr)
        session.commit()
        session.refresh(fr)
        for card in (old, new, fr):
            _deck(session, user.id, card, practiced=True)
        _deck(session, other.id, old)
        session.add_all([
            UserCourse(user_id=user.id, native_language_code="en", learning_language_code="it", generation=1),
            UserCourse(user_id=user.id, native_language_code="en", learning_language_code="fr", generation=1),
            UserCourse(user_id=other.id, native_language_code="en", learning_language_code="it", generation=1),
        ])
        session.commit()
        headers, user_id, other_id, fr_id = bearer(user), user.id, other.id, fr.id
    assert client.delete("/api/v1/course/progress", params=PARAMS, headers=headers).status_code == 204
    with Session(engine) as session:
        mine = session.exec(select(UserTheoryCard).where(UserTheoryCard.user_id == user_id)).all()
        assert [d.theory_card_id for d in mine] == [fr_id]  # the other pair stays
        assert len(session.exec(select(UserTheoryCard).where(UserTheoryCard.user_id == other_id)).all()) == 1
        pins = session.exec(select(UserCourse)).all()
        assert sorted((p.user_id, p.learning_language_code) for p in pins) == sorted(
            [(user_id, "fr"), (user_id, "it"), (other_id, "it")]
        )
    body = client.get("/api/v1/course", params=PARAMS, headers=headers).json()
    assert body["generation"] == 1  # the newer one is not ready (too few written cards): theirs again
    assert all(not s["in_deck"] and not s["practiced"] for s in body["steps"])


def test_reset_progress_without_progress_is_fine(client):
    with Session(engine) as session:
        headers = bearer(_setup(session))
    assert client.delete("/api/v1/course/progress", params=PARAMS, headers=headers).status_code == 204


def test_a_free_user_starts_no_new_card_above_a1(client):
    with Session(engine) as session:
        user = _setup(session)
        a1 = _card(session, "nouns.gender.basic", 1)
        fresh = _card(session, "verbs.past.regular", 2, cefr="A2")
        learned = _card(session, "verbs.past.irregular", 3, cefr="A2")
        _deck(session, user.id, learned)
        headers = bearer(user)
        ids = [a1.id, fresh.id, learned.id]

    def open_ids():
        body = client.post("/api/v1/course/review", json={**PARAMS, "card_ids": ids}, headers=headers).json()
        return {c["id"] for c in body}

    def locked():
        return [s["locked"] for s in client.get("/api/v1/course", params=PARAMS, headers=headers).json()["steps"]]

    assert locked() == [False, True, False]
    assert open_ids() == {ids[0], ids[2]}
    refused = client.get(f"/api/v1/course/cards/{ids[1]}", headers=headers)
    assert (refused.status_code, refused.json()["detail"]) == (403, "premium_required")
    assert client.post(f"/api/v1/course/cards/{ids[1]}/examples/0/audio", headers=headers).status_code == 403
    assert client.get(f"/api/v1/course/cards/{ids[2]}", headers=headers).status_code == 200

    with Session(engine) as session:
        grant_legacy_subscription(session, user.id)
        session.commit()
    assert locked() == [False, False, False]
    assert open_ids() == set(ids)
    assert client.get(f"/api/v1/course/cards/{ids[1]}", headers=headers).status_code == 200
