"""Theory cards in review lessons, and their answers on completion."""
from datetime import datetime, timedelta

from factories import ensure_lang, learn_in
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import Concept, Exercise, Lemma, LemmaScript, Lesson, UserCourse, UserTheoryCard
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


def test_complete_leaves_out_bad_items(client, test_user, caplog):
    user, headers = test_user
    with Session(engine) as session:
        _setup(session, user.id)
        ensure_lang(session, "fr")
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
        [_theory(gen2_id)],
    ]
    for items in bad:
        r = _complete(client, headers, user.id, items)
        assert r.status_code == 200 and r.json()["updated_theory_cards_count"] == 0, (items, r.text)
    assert "left out" in caplog.text and f"theory card {gen2_id}" in caplog.text
    assert _deck_row(card_id) is None
    with Session(engine) as session:
        assert session.exec(select(Exercise)).first() is None
        assert session.exec(select(Lesson)).first() is None  # nothing left to record
    # the valid item is recorded, the bad ones (another card's question, unknown, another pair) are not
    items = [_theory(card_id), _theory(card_id, q_id, "theory_question"), _theory(99999), _theory(fr_id)]
    r = _complete(client, headers, user.id, items)
    assert r.status_code == 200 and r.json()["updated_theory_cards_count"] == 1, r.text
    assert _deck_row(card_id).leitner_bin == 1
    with Session(engine) as session:
        rows = session.exec(select(Exercise)).all()
        assert [(e.exercise_type, e.theory_question_id) for e in rows] == [("theory_discovery", None)]


def test_question_answer_without_its_question_id_is_dropped_not_rejected(client, test_user, caplog):
    user, headers = test_user
    with Session(engine) as session:
        _setup(session, user.id)
        card_id = _card(session, "a.b.c", 1).id
        concept = Concept(user_id=user.id, term="ciao")
        session.add(concept)
        session.commit()
        session.refresh(concept)
        lemma = Lemma(concept_id=concept.id, language_code="it", description="Greeting", status="active", source="test")
        session.add(lemma)
        session.commit()
        session.refresh(lemma)
        lemma_id = lemma.id
        if session.exec(select(LemmaScript).where(LemmaScript.lemma_id == lemma_id, LemmaScript.script_id == 1)).first() is None:
            session.add(LemmaScript(lemma_id=lemma_id, script_id=1, text="ciao"))
            session.commit()
    body = {
        "user_id": user.id, "kind": "new",
        "exercises": [{
            "lemma_id": lemma_id, "script_id": 1, "exercise_type": "match_info_image", "result": "success",
            "start_time": "2026-01-01T10:00:00Z", "end_time": "2026-01-01T10:00:10Z",
        }],
        "theory_exercises": [_theory(card_id, None, "theory_question")],
    }
    r = client.post("/api/v1/lessons/complete", json=body, headers=headers)
    assert r.status_code == 200, r.text
    assert r.json()["updated_theory_cards_count"] == 0
    assert "left out" in caplog.text
    with Session(engine) as session:
        rows = session.exec(select(Exercise)).all()
        assert [e.exercise_type for e in rows] == ["match_info_image"]  # the word answer, not the bad item


def test_complete_checks_the_lessons_own_native_language(client, test_user):
    user, headers = test_user
    with Session(engine) as session:
        _setup(session, user.id)  # the user's native language is now en
        ensure_lang(session, "nl")
        nl_card = _card(session, "a.b.nl", 1)
        nl_card.native_language_code = "nl"
        session.add(nl_card)
        session.add(UserCourse(user_id=user.id, native_language_code="nl", learning_language_code="it", generation=1))
        session.commit()
        en_id, nl_id = _card(session, "a.b.en", 2).id, nl_card.id

    def complete(items, native=None):
        body = {"user_id": user.id, "kind": "new", "exercises": [], "theory_exercises": items}
        if native:
            body["native_language"] = native
        r = client.post("/api/v1/lessons/complete", json=body, headers=headers)
        assert r.status_code == 200, r.text
        return r.json()["updated_theory_cards_count"]

    assert complete([_theory(nl_id)]) == 0  # checked against the user's en: another pair
    assert complete([_theory(en_id)], native="nl") == 0  # an en-it card in a lesson made for nl-it
    assert _deck_row(en_id) is None and _deck_row(nl_id) is None
    assert complete([_theory(nl_id)], native="nl") == 1  # the lesson was made for nl-it
    assert _deck_row(nl_id).leitner_bin == 1


def test_complete_discovery_of_a_card_in_the_deck_keeps_its_bin(client, test_user):
    user, headers = test_user
    with Session(engine) as session:
        _setup(session, user.id)
        card = _card(session, "a.b.c", 1)
        _deck(session, user.id, card, bin_=3)
        card_id = card.id
    before = _deck_row(card_id)
    r = _complete(client, headers, user.id, [_theory(card_id, result="fail")], kind="learned")
    assert r.status_code == 200, r.text
    after = _deck_row(card_id)
    assert (after.leitner_bin, after.next_review_at) == (3, before.next_review_at)
    with Session(engine) as session:
        assert session.exec(select(Exercise)).one().exercise_type == "theory_discovery"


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
        "updated_user_lemmas_count": 1, "updated_theory_cards_count": 0, "updated_symbol_cards_count": 0,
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


def test_practice_answer_marks_the_card_practiced_whatever_the_result(client, test_user):
    user, headers = test_user
    with Session(engine) as session:
        _setup(session, user.id)
        card = _card(session, "a.b.c", 1)
        question_id = _question(session, card, "q1").id
        _deck(session, user.id, card, bin_=2)
        outside = _card(session, "a.b.d", 2)  # answered in practice, but not in the deck
        outside_q = _question(session, outside, "q1").id
        card_id, outside_id = card.id, outside.id
    before = _deck_row(card_id)
    assert before.practiced_at is None
    answers = [
        _theory(card_id, question_id, "theory_question", result="fail"),
        _theory(outside_id, outside_q, "theory_question"),
    ]
    r = _complete(client, headers, user.id, answers, kind="practice")
    assert r.status_code == 200, r.text
    after = _deck_row(card_id)
    assert after.practiced_at is not None
    assert (after.leitner_bin, after.next_review_at, after.last_review_time) == (
        before.leitner_bin, before.next_review_at, before.last_review_time,
    )
    assert _deck_row(outside_id) is None


def test_learned_and_new_lessons_leave_practiced_unset(client, test_user):
    user, headers = test_user
    with Session(engine) as session:
        _setup(session, user.id)
        card = _card(session, "a.b.c", 1)
        question_id = _question(session, card, "q1").id
        _deck(session, user.id, card, bin_=2)
        card_id = card.id
    for kind in ("learned", "new"):
        r = _complete(client, headers, user.id, [_theory(card_id, question_id, "theory_question")], kind=kind)
        assert r.status_code == 200, r.text
        assert _deck_row(card_id).practiced_at is None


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


def test_bad_theory_item_keeps_the_word_answers(client, test_user):
    user, headers = test_user
    with Session(engine) as session:
        ensure_lang(session, "it")
        lemma_id, script_id = _word_card(session, user.id)
        card_id = _card(session, "a.b.c", 1).id  # a catalog exists, the user has no pin yet
    body = {"user_id": user.id, "kind": "learned", "client_lesson_id": "x1",
            "exercises": [_word(lemma_id, script_id)], "theory_exercises": [_theory(99999), _theory(card_id)]}
    r = client.post("/api/v1/lessons/complete", json=body, headers=headers)
    assert r.status_code == 200, r.text
    assert r.json()["created_exercises_count"] == 1 and r.json()["updated_theory_cards_count"] == 0
    assert _word_bin(user.id) == 2
    with Session(engine) as session:
        assert len(session.exec(select(Lesson)).all()) == 1
        assert [e.user_lemma_script_id is not None for e in session.exec(select(Exercise)).all()] == [True]
        assert session.exec(select(UserCourse)).first() is None  # completing never pins
        assert session.exec(select(UserTheoryCard)).first() is None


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
        "updated_user_lemmas_count": 1, "updated_theory_cards_count": 1, "updated_symbol_cards_count": 0,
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
