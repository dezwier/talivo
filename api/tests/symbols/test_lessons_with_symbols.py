"""Symbol answers on lesson completion, and deleting a user who has symbol cards."""
from datetime import datetime, timedelta

from factories import bearer, ensure_lang, learn_in, make_user
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import Exercise, Lesson, User, UserSymbolCard
from app.services.srs_service import update_srs_for_symbol_card
from app.services.user_service import (
    delete_all_user_data_keep_account,
    delete_user_account,
    delete_user_lemma_progress_for_language,
)

KEYS = ["hiragana.a", "hiragana.i", "hiragana.u", "hiragana.e"]


def _setup(user_id, learning="jp"):
    with Session(engine) as session:
        ensure_lang(session, "jp")
        learn_in(session, user_id, learning, native="en")


def _symbol(key, kind="symbol_discovery", result="success", language="jp"):
    return {
        "language_code": language, "symbol_key": key, "exercise_type": kind, "result": result,
        "start_time": (datetime.utcnow() - timedelta(seconds=20)).isoformat() + "Z",
        "end_time": datetime.utcnow().isoformat() + "Z",
    }


def _new_lesson(keys=KEYS):
    """A lesson that learns the symbols: each is shown, matched, traced and drawn."""
    kinds = ("symbol_discovery", "symbol_match", "symbol_trace", "symbol_draw")
    return [_symbol(key, kind) for key in keys for kind in kinds]


def _complete(client, headers, user_id, symbols, cid=None, kind="new"):
    body = {"user_id": user_id, "kind": kind, "exercises": [], "symbol_exercises": symbols}
    if cid:
        body["client_lesson_id"] = cid
    return client.post("/api/v1/lessons/complete", json=body, headers=headers)


def _card(key, user_id=None):
    with Session(engine) as session:
        query = select(UserSymbolCard).where(UserSymbolCard.symbol_key == key)
        if user_id is not None:
            query = query.where(UserSymbolCard.user_id == user_id)
        return session.exec(query).first()


def _make_due(key):
    with Session(engine) as session:
        row = session.exec(select(UserSymbolCard).where(UserSymbolCard.symbol_key == key)).one()
        row.next_review_at = datetime.utcnow() - timedelta(hours=1)
        session.add(row)
        session.commit()


def test_new_lesson_of_symbols_only_puts_cards_in_bin_1(client, test_user):
    user, headers = test_user
    _setup(user.id)
    response = _complete(client, headers, user.id, _new_lesson())
    assert response.status_code == 200, response.text
    assert response.json() == {
        "message": "Lesson completed successfully", "created_exercises_count": 0,
        "updated_user_lemmas_count": 0, "updated_theory_cards_count": 0, "updated_symbol_cards_count": 4,
    }
    for key in KEYS:
        row = _card(key)
        assert row.leitner_bin == 1 and row.next_review_at is not None and row.language_code == "jp"
    with Session(engine) as session:
        lesson = session.exec(select(Lesson)).one()
        assert (lesson.learning_language, lesson.kind) == ("jp", "new")
        assert lesson.start_time < lesson.end_time
        rows = session.exec(select(Exercise)).all()
        assert len(rows) == 16 and all(e.user_symbol_card_id and e.user_lemma_script_id is None for e in rows)
    board = client.get("/api/v1/symbols?learning_language=jp&native_language=en", headers=headers).json()
    first = board["decks"][0]["groups"][0]["symbols"][0]
    assert (first["key"], first["in_deck"], first["leitner_bin"], first["due"]) == ("hiragana.a", True, 1, False)


def test_new_symbol_with_a_fail_still_goes_to_bin_1(client, test_user):
    user, headers = test_user
    _setup(user.id)
    items = [_symbol("hiragana.a"), _symbol("hiragana.a", "symbol_draw", "fail")]
    assert _complete(client, headers, user.id, items).json()["updated_symbol_cards_count"] == 1
    assert _card("hiragana.a").leitner_bin == 1


def test_lesson_takes_the_symbols_language_not_the_users_current_one(client, test_user):
    user, headers = test_user
    _setup(user.id, learning="it")  # switched language since the lesson was made
    response = _complete(client, headers, user.id, [_symbol("hiragana.a")])
    assert response.status_code == 200 and response.json()["updated_symbol_cards_count"] == 1
    with Session(engine) as session:
        assert session.exec(select(Lesson)).one().learning_language == "jp"


def test_retried_save_counts_once(client, test_user):
    user, headers = test_user
    _setup(user.id)
    items = _new_lesson(KEYS[:2])
    first = _complete(client, headers, user.id, items, cid="retry-1")
    second = _complete(client, headers, user.id, items, cid="retry-1")
    assert first.status_code == 200 and second.status_code == 200
    assert first.json()["updated_symbol_cards_count"] == 2
    assert second.json()["message"] == "Lesson already recorded"
    assert second.json()["updated_symbol_cards_count"] == 2
    assert _card("hiragana.a").leitner_bin == 1
    with Session(engine) as session:
        assert len(session.exec(select(Lesson)).all()) == 1
        assert len(session.exec(select(Exercise)).all()) == 8


def test_review_when_due_moves_up_and_a_fail_moves_down(client, test_user):
    user, headers = test_user
    _setup(user.id)
    _complete(client, headers, user.id, _new_lesson(KEYS[:1]))
    # not due yet: a review changes nothing
    r = _complete(client, headers, user.id, [_symbol("hiragana.a", "symbol_draw")], kind="learned")
    assert r.status_code == 200 and _card("hiragana.a").leitner_bin == 1
    _make_due("hiragana.a")
    r = _complete(client, headers, user.id, [_symbol("hiragana.a", "symbol_draw")], kind="learned")
    assert r.json()["updated_symbol_cards_count"] == 1
    assert _card("hiragana.a").leitner_bin == 2
    _make_due("hiragana.a")
    _complete(client, headers, user.id, [_symbol("hiragana.a", "symbol_draw", "hint")], kind="learned")
    assert _card("hiragana.a").leitner_bin == 2
    _make_due("hiragana.a")
    _complete(client, headers, user.id, [_symbol("hiragana.a", "symbol_draw")], kind="learned")
    assert _card("hiragana.a").leitner_bin == 3
    _make_due("hiragana.a")
    _complete(client, headers, user.id, [_symbol("hiragana.a", "symbol_draw", "fail")], kind="learned")
    row = _card("hiragana.a")
    assert row.leitner_bin == 1 and row.next_review_at > datetime.utcnow()


def test_seeing_a_known_symbol_again_is_no_leitner_result(client, test_user):
    user, headers = test_user
    _setup(user.id)
    _complete(client, headers, user.id, _new_lesson(KEYS[:1]))
    _make_due("hiragana.a")
    before = _card("hiragana.a")
    r = _complete(client, headers, user.id, [_symbol("hiragana.a", "symbol_discovery")], kind="learned")
    assert r.status_code == 200
    after = _card("hiragana.a")
    assert (after.leitner_bin, after.next_review_at) == (1, before.next_review_at)
    with Session(engine) as session:  # stored all the same
        assert len(session.exec(select(Exercise)).all()) == 5
        lesson = session.exec(select(Lesson).order_by(Lesson.id.desc())).first()
        rows = list(session.exec(select(Exercise).where(Exercise.lesson_id == lesson.id)).all())
        card = session.get(UserSymbolCard, after.id)
        update_srs_for_symbol_card(session, card, lesson.id, rows)
        assert card.leitner_bin == 1


def test_practice_leaves_bins_alone(client, test_user):
    user, headers = test_user
    _setup(user.id)
    _complete(client, headers, user.id, _new_lesson(KEYS[:1]))
    _make_due("hiragana.a")
    before = _card("hiragana.a")
    items = [_symbol("hiragana.a", "symbol_draw", "fail"), _symbol("hiragana.i", "symbol_draw")]
    r = _complete(client, headers, user.id, items, kind="practice", cid="practice-1")
    assert r.status_code == 200 and r.json()["updated_symbol_cards_count"] == 0, r.text
    after = _card("hiragana.a")
    assert (after.leitner_bin, after.next_review_at, after.last_review_time) == (
        before.leitner_bin, before.next_review_at, before.last_review_time,
    )
    assert _card("hiragana.i") is None  # practice puts nothing in the deck
    with Session(engine) as session:
        assert len(session.exec(select(Exercise)).all()) == 6
    again = _complete(client, headers, user.id, items, kind="practice", cid="practice-1")
    assert again.json()["updated_symbol_cards_count"] == 0


def test_unknown_key_is_dropped_and_the_rest_is_kept(client, test_user, caplog):
    user, headers = test_user
    _setup(user.id)
    items = [
        _symbol("hiragana.nope"), _symbol("hiragana.a"), _symbol("hiragana.a", "symbol_draw"),
        _symbol("hiragana.i", language="it"),
    ]
    r = _complete(client, headers, user.id, items)
    assert r.status_code == 200 and r.json()["updated_symbol_cards_count"] == 1, r.text
    assert "symbol hiragana.nope (jp) left out: unknown symbol" in caplog.text
    assert "symbol hiragana.i (it) left out" in caplog.text
    assert _card("hiragana.a").leitner_bin == 1 and _card("hiragana.nope") is None
    with Session(engine) as session:
        assert len(session.exec(select(Exercise)).all()) == 2


def test_only_unknown_keys_is_nothing_to_record_not_an_error(client, test_user):
    user, headers = test_user
    _setup(user.id)
    r = _complete(client, headers, user.id, [_symbol("hiragana.nope"), _symbol("x", language="it")])
    assert r.status_code == 200, r.text  # a 400 would make the app delete the lesson
    assert r.json()["updated_symbol_cards_count"] == 0 and "Nothing to record" in r.json()["message"]
    with Session(engine) as session:
        assert session.exec(select(Lesson)).first() is None


def test_lesson_without_any_exercise_is_still_refused(client, test_user):
    user, headers = test_user
    _setup(user.id)
    assert _complete(client, headers, user.id, []).status_code == 400


def test_exercise_type_is_checked(client, test_user):
    user, headers = test_user
    _setup(user.id)
    assert _complete(client, headers, user.id, [_symbol("hiragana.a", "symbol_other")]).status_code == 422


def _learn_some(client, prefix):
    user = make_user(prefix=prefix)
    _setup(user.id)
    assert _complete(client, bearer(user), user.id, _new_lesson(KEYS[:2])).status_code == 200
    return user.id


def test_account_deletion_with_symbol_cards(client):
    user_id = _learn_some(client, "leaver")
    other_id = _learn_some(client, "stayer")
    with Session(engine) as session:
        delete_user_account(session, user_id)
    with Session(engine) as session:
        assert session.get(User, user_id) is None
        assert {c.user_id for c in session.exec(select(UserSymbolCard)).all()} == {other_id}
        assert len(session.exec(select(Exercise)).all()) == 8
        assert [lesson.user_id for lesson in session.exec(select(Lesson)).all()] == [other_id]


def test_data_reset_and_language_reset_clear_symbol_cards(client):
    user_id = _learn_some(client, "resetter")
    other_id = _learn_some(client, "stayer")
    with Session(engine) as session:
        assert delete_user_lemma_progress_for_language(session, user_id, "it")["exercises_deleted"] == 0
        assert len(session.exec(select(UserSymbolCard)).all()) == 4
        assert delete_user_lemma_progress_for_language(session, user_id, "jp")["exercises_deleted"] == 8
        assert {c.user_id for c in session.exec(select(UserSymbolCard)).all()} == {other_id}
    with Session(engine) as session:
        delete_all_user_data_keep_account(session, other_id)
    with Session(engine) as session:
        assert session.exec(select(UserSymbolCard)).first() is None
        assert session.exec(select(Exercise)).first() is None
        assert session.get(User, other_id) is not None


def test_a_symbol_learned_in_one_language_is_learned_in_another_that_has_it(client, test_user):
    """Russian а is Bulgarian and Ukrainian а: one card. г is g in Russian and Bulgarian but h in
    Ukrainian: there it is another card."""
    import importlib.util
    from pathlib import Path

    from app.services.symbol_service.content import shared_key

    user, headers = test_user
    with Session(engine) as session:
        for language in ("ru", "bg", "uk"):
            ensure_lang(session, language)
        learn_in(session, user.id, "ru", native="en")
    lesson = [_symbol(key, kind, language="ru") for key in ("cyrillic.a", "cyrillic.g")
              for kind in ("symbol_discovery", "symbol_draw")]
    assert _complete(client, headers, user.id, lesson).json()["updated_symbol_cards_count"] == 2
    assert _card("cyrillic.a").shared_key == shared_key("ru", "cyrillic.a") == shared_key("bg", "cyrillic.a")
    assert shared_key("uk", "cyrillic.h") != shared_key("ru", "cyrillic.g") and shared_key("xx", "cyrillic.a") is None

    def board(language):
        data = client.get(f"/api/v1/symbols?learning_language={language}&native_language=en", headers=headers).json()
        return {s["symbol"]: s for deck in data["decks"] for g in deck["groups"] for s in g["symbols"]}

    assert board("bg")["а"]["leitner_bin"] == 1 and board("bg")["г"]["in_deck"]
    assert board("uk")["а"]["in_deck"] and not board("uk")["г"]["in_deck"] and not board("uk")["б"]["in_deck"]

    # Reviewed in Bulgarian, it is the same card: no second row, and Russian shows the new bin.
    _make_due("cyrillic.a")
    review = [_symbol("cyrillic.a", "symbol_match", language="bg")]
    assert _complete(client, headers, user.id, review, kind="learned").json()["updated_symbol_cards_count"] == 1
    with Session(engine) as session:
        rows = session.exec(select(UserSymbolCard).where(UserSymbolCard.symbol_key == "cyrillic.a")).all()
        assert len(rows) == 1 and rows[0].language_code == "ru" and rows[0].leitner_bin == 2
    assert board("ru")["а"]["leitner_bin"] == 2

    # Cards from before the shared key get it from the migration; a user's doubles become one.
    path = Path(__file__).resolve().parents[2] / "alembic" / "versions" / "232_symbol_card_shared_key.py"
    spec = importlib.util.spec_from_file_location("migration_232", path)
    migration = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(migration)
    with Session(engine) as session:
        for row in session.exec(select(UserSymbolCard)).all():
            row.shared_key = None
            session.add(row)
        session.add(UserSymbolCard(user_id=user.id, language_code="bg", symbol_key="cyrillic.a", leitner_bin=1))
        session.commit()
        assert migration.backfill(session.connection()) == 1
        session.commit()
        rows = session.exec(select(UserSymbolCard).where(UserSymbolCard.symbol_key == "cyrillic.a")).all()
        assert [(r.language_code, r.leitner_bin, bool(r.shared_key)) for r in rows] == [("ru", 2, True)]
        assert session.exec(select(Exercise).where(Exercise.user_symbol_card_id == rows[0].id)).all()

    # Starting Bulgarian over starts the shared letters over everywhere; Russian keeps nothing of them.
    assert client.delete("/api/v1/symbols/progress?learning_language=bg", headers=headers).status_code == 204
    assert not board("ru")["а"]["in_deck"] and not board("ru")["г"]["in_deck"]
