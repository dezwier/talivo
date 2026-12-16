"""Theory cards in review lessons, and their answers on completion."""
from datetime import datetime, timedelta

from factories import ensure_lang, learn_in
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import Exercise, Lesson, UserCourse, UserTheoryCard
from tests.course.test_course_api import _card, _deck, _question
from tests.lessons.conftest import FILTER_CONFIG


def _setup(session, user_id):
    ensure_lang(session, "it")
    learn_in(session, user_id, "it", native="en")
    session.add(UserCourse(user_id=user_id, native_language_code="en", learning_language_code="it", generation=1))
    session.commit()  # the user has seen the board, which pins generation 1


def _generate(client, headers, **extra):
    body = {"filter_config": FILTER_CONFIG, "language": "it", "native_language": "en", **extra}
    return client.post("/api/v1/lessons/generate", json=body, headers=headers)


def _theory(card_id, question_id=None, kind="theory_discovery", result="success"):
    return {
        "theory_card_id": card_id, "theory_question_id": question_id, "exercise_type": kind,
        "result": result, "start_time": (datetime.utcnow() - timedelta(seconds=20)).isoformat() + "Z",
        "end_time": datetime.utcnow().isoformat() + "Z",
    }


def _complete(client, headers, user_id, theory, cid=None, kind="new"):
    body = {"user_id": user_id, "kind": kind, "exercises": [], "theory_exercises": theory}
    if cid:
        body["client_lesson_id"] = cid
    return client.post("/api/v1/lessons/complete", json=body, headers=headers)


def _deck_row(card_id):
    with Session(engine) as session:
        return session.exec(select(UserTheoryCard).where(UserTheoryCard.theory_card_id == card_id)).first()


def test_generate_without_flag_is_unchanged(client, test_user):
    user, headers = test_user
    with Session(engine) as session:
        _setup(session, user.id)
        _deck(session, user.id, _card(session, "a.b.c", 1))
    body = _generate(client, headers, card_mode="learned", max_n=14).json()
    assert body["theory_cards"] == []


def test_generate_learned_adds_due_theory_cards(client, test_user):
    user, headers = test_user
    with Session(engine) as session:
        _setup(session, user.id)
        due = [_card(session, f"a.b.c{i}", i) for i in range(1, 4)]
        for card in due:
            _deck(session, user.id, card)
        _deck(session, user.id, _card(session, "a.b.later", 4), due=False)
        _card(session, "a.b.new", 5)
        ensure_lang(session, "fr")
        other = _card(session, "a.b.fr", 6)
        other.learning_language_code = "fr"
        session.add(other)
        session.commit()
        _deck(session, user.id, other)
        due_ids = {c.id for c in due}
    body = _generate(client, headers, card_mode="learned", max_n=14, include_theory=True).json()
    ids = [c["id"] for c in body["theory_cards"]]
    assert len(ids) == 2 and set(ids) <= due_ids
    assert len(_generate(client, headers, card_mode="learned", max_n=3, include_theory=True).json()["theory_cards"]) == 1
    practice = _generate(client, headers, card_mode="practice", max_n=70, include_theory=True).json()
    assert len(practice["theory_cards"]) == 4  # the deck of the pair, due or not, not the new card


def test_complete_discovery_puts_card_in_bin_1(client, test_user):
    user, headers = test_user
    with Session(engine) as session:
        _setup(session, user.id)
        card_id = _card(session, "a.b.c", 1).id
    response = _complete(client, headers, user.id, [_theory(card_id)])
    assert response.status_code == 200, response.text
    body = response.json()
    assert body["updated_theory_cards_count"] == 1 and body["created_exercises_count"] == 0
    row = _deck_row(card_id)
    assert row.leitner_bin == 1 and row.next_review_at is not None


def test_complete_question_answers(client, test_user):
    user, headers = test_user
    with Session(engine) as session:
        _setup(session, user.id)
        card = _card(session, "a.b.c", 1)
        question_id = _question(session, card, "q1").id
        _deck(session, user.id, card, bin_=2)
        card_id = card.id
    r = _complete(client, headers, user.id, [_theory(card_id, question_id, "theory_question")], kind="learned")
    assert r.status_code == 200, r.text
    assert _deck_row(card_id).leitner_bin == 3
    with Session(engine) as session:  # due again
        row = session.exec(select(UserTheoryCard).where(UserTheoryCard.theory_card_id == card_id)).one()
        row.next_review_at = datetime.utcnow() - timedelta(hours=1)
        session.add(row)
        session.commit()
    r = _complete(client, headers, user.id, [_theory(card_id, question_id, "theory_question", "fail")], kind="learned")
    assert _deck_row(card_id).leitner_bin < 3
    with Session(engine) as session:
        rows = session.exec(select(Exercise).where(Exercise.theory_question_id == question_id)).all()
        assert len(rows) == 2 and all(e.user_theory_card_id == _deck_row(card_id).id for e in rows)
        assert {e.exercise_type for e in rows} == {"theory_question"}


def test_complete_retry_counts_once(client, test_user):
    user, headers = test_user
    with Session(engine) as session:
        _setup(session, user.id)
        card_id = _card(session, "a.b.c", 1).id
    items = [_theory(card_id)]
    assert _complete(client, headers, user.id, items, cid="retry-1").status_code == 200
    second = _complete(client, headers, user.id, items, cid="retry-1")
    assert second.status_code == 200
    assert _deck_row(card_id).leitner_bin == 1
    with Session(engine) as session:
        assert len(session.exec(select(Lesson).where(Lesson.user_id == user.id)).all()) == 1
        assert len(session.exec(select(Exercise)).all()) == 1


def test_complete_rejects_foreign_card_and_question(client, test_user):
    user, headers = test_user
    with Session(engine) as session:
        _setup(session, user.id)
        card = _card(session, "a.b.c", 1)
        other = _card(session, "a.b.d", 2)
        foreign_q = _question(session, other, "q")
        empty = _card(session, "a.b.e", 3, content=None)
        gen2 = _card(session, "a.b.f", 4, generation=2)
        fr = _card(session, "a.b.g", 5)
        fr.learning_language_code = "fr"
        session.add(fr)
        session.commit()
        ids = (card.id, foreign_q.id, empty.id, gen2.id, fr.id)
    card_id, q_id, empty_id, gen2_id, fr_id = ids
    bad = [
        [_theory(card_id, q_id, "theory_question")], [_theory(99999)], [_theory(empty_id)],
        [_theory(gen2_id)], [_theory(fr_id)],
        [_theory(card_id), _theory(99999)],  # valid item first: nothing is written
    ]
    for items in bad:
        assert _complete(client, headers, user.id, items).status_code == 400, items
    assert _deck_row(card_id) is None
    with Session(engine) as session:
        assert session.exec(select(Exercise)).first() is None


def test_old_payload_still_completes(client, test_user):
    user, headers = test_user
    with Session(engine) as session:
        script_id = learn_in(session, user.id, "en")
        from factories import make_card
        uls = make_card(session, user_id=user.id, term="cat", leitner_bin=1,
                        next_review_at=datetime.utcnow() - timedelta(days=1))
        session.commit()
        lemma_id = uls.lemma_id
    payload = {
        "user_id": user.id, "kind": "learned",
        "exercises": [{
            "lemma_id": lemma_id, "script_id": script_id, "exercise_type": "match_info_image",
            "result": "success", "start_time": "2026-01-01T10:00:00Z", "end_time": "2026-01-01T10:00:10Z",
        }],
    }
    body = client.post("/api/v1/lessons/complete", json=payload, headers=headers).json()
    assert body == {
        "message": "Lesson completed successfully", "created_exercises_count": 1,
        "updated_user_lemmas_count": 1, "updated_theory_cards_count": 0,
    }


def test_practice_lesson_stores_answers_but_leaves_bins_alone(client, test_user):
    user, headers = test_user
    with Session(engine) as session:
        _setup(session, user.id)
        card = _card(session, "a.b.c", 1)
        question_id = _question(session, card, "q1").id
        _deck(session, user.id, card, bin_=2)
        card_id = card.id
    before = _deck_row(card_id)
    bin_, due = before.leitner_bin, before.next_review_at
    r = _complete(client, headers, user.id, [_theory(card_id, question_id, "theory_question")], kind="practice")
    assert r.status_code == 200, r.text
    assert r.json()["updated_theory_cards_count"] == 0
    after = _deck_row(card_id)
    assert (after.leitner_bin, after.next_review_at) == (bin_, due)
    with Session(engine) as session:
        rows = session.exec(select(Exercise).where(Exercise.theory_question_id == question_id)).all()
        assert len(rows) == 1 and rows[0].exercise_type == "theory_question"


def _word_card(session, user_id, term="cat"):
    from factories import make_card
    script_id = learn_in(session, user_id, "it", native="en")
    uls = make_card(session, user_id=user_id, term=term, language_code="it", leitner_bin=1,
                    next_review_at=datetime.utcnow() - timedelta(days=1))
    session.commit()
    return uls.lemma_id, script_id


def _word(lemma_id, script_id):
    return {
        "lemma_id": lemma_id, "script_id": script_id, "exercise_type": "match_info_image",
        "result": "success", "start_time": (datetime.utcnow() - timedelta(seconds=10)).isoformat() + "Z",
        "end_time": datetime.utcnow().isoformat() + "Z",
    }


def _word_bin(user_id):
    from app.models.models import UserLemmaScript
    with Session(engine) as session:
        return session.exec(select(UserLemmaScript).where(UserLemmaScript.user_id == user_id)).one().leitner_bin


def test_bad_theory_item_for_unpinned_user_keeps_nothing(client, test_user):
    user, headers = test_user
    with Session(engine) as session:
        ensure_lang(session, "it")
        lemma_id, script_id = _word_card(session, user.id)
        card_id = _card(session, "a.b.c", 1).id  # a catalog exists, the user has no pin yet
    body = {"user_id": user.id, "kind": "learned", "client_lesson_id": "x1",
            "exercises": [_word(lemma_id, script_id)], "theory_exercises": [_theory(99999)]}
    assert client.post("/api/v1/lessons/complete", json=body, headers=headers).status_code == 400
    with Session(engine) as session:
        assert session.exec(select(Lesson)).first() is None
        assert session.exec(select(Exercise)).first() is None
        assert session.exec(select(UserCourse)).first() is None
    assert _word_bin(user.id) == 1
    # a card of a catalog the user was never pinned to is rejected as well
    body["theory_exercises"] = [_theory(card_id)]
    assert client.post("/api/v1/lessons/complete", json=body, headers=headers).status_code == 400
    body["theory_exercises"] = []
    assert client.post("/api/v1/lessons/complete", json=body, headers=headers).status_code == 200
    assert _word_bin(user.id) == 2


def test_mixed_lesson_updates_both(client, test_user):
    user, headers = test_user
    with Session(engine) as session:
        ensure_lang(session, "it")
        lemma_id, script_id = _word_card(session, user.id)
        card = _card(session, "a.b.c", 1)
        session.add(UserCourse(user_id=user.id, native_language_code="en", learning_language_code="it", generation=1))
        session.commit()
        card_id = card.id
    body = {"user_id": user.id, "kind": "new", "exercises": [_word(lemma_id, script_id)],
            "theory_exercises": [_theory(card_id)]}
    mixed = client.post("/api/v1/lessons/complete", json=body, headers=headers)
    assert mixed.status_code == 200, mixed.text
    assert mixed.json() == {
        "message": "Lesson completed successfully", "created_exercises_count": 1,
        "updated_user_lemmas_count": 1, "updated_theory_cards_count": 1,
    }
    assert _word_bin(user.id) == 2 and _deck_row(card_id).leitner_bin == 1


def test_practice_answer_for_card_without_deck_row(client, test_user):
    user, headers = test_user
    with Session(engine) as session:
        _setup(session, user.id)
        card = _card(session, "a.b.c", 1)
        question_id = _question(session, card, "q1").id
        card_id = card.id
    r = _complete(client, headers, user.id, [_theory(card_id, question_id, "theory_question")],
                  cid="p1", kind="practice")
    assert r.status_code == 200 and r.json()["updated_theory_cards_count"] == 0
    assert _deck_row(card_id) is None
    with Session(engine) as session:
        row = session.exec(select(Exercise)).one()
        assert row.user_theory_card_id is None and row.theory_question_id == question_id
    again = _complete(client, headers, user.id, [_theory(card_id, question_id, "theory_question")],
                      cid="p1", kind="practice")
    assert again.json()["updated_theory_cards_count"] == 0
