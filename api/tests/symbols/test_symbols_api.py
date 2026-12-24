"""The Symbols API: status, the board with the learner's state, audio, reset."""
from datetime import datetime, timedelta

from factories import ensure_japanese_scripts, ensure_lang, ensure_script, make_user
from sqlmodel import Session, select

from app.core.database import engine
from app.models.enums import LemmaEntryKind
from app.models.models import Concept, Exercise, Lemma, LemmaScript, Lesson, UserSymbolCard
from app.services import audio_service
from app.services.symbol_service import read

NOW = datetime.utcnow()


def _card(session, user_id, key, *, bin_=1, due=True, graduated=False, language="jp"):
    card = UserSymbolCard(
        user_id=user_id, language_code=language, symbol_key=key, leitner_bin=bin_,
        next_review_at=NOW + timedelta(hours=-1 if due else 24),
        graduated_at=NOW if graduated else None,
    )
    session.add(card)
    session.commit()
    session.refresh(card)
    return card


def _word(session, jp_texts: dict[int, str], native: dict[str, str], kind=LemmaEntryKind.WORD):
    """A concept with a Japanese lemma (text per script id) and native lemmas (Latin, script 1)."""
    concept = Concept(term=next(iter(native.values()), "x"))
    session.add(concept)
    session.flush()
    lemma = Lemma(concept_id=concept.id, language_code="jp", entry_kind=kind)
    session.add(lemma)
    session.flush()
    for script_id, text in jp_texts.items():
        session.add(LemmaScript(lemma_id=lemma.id, script_id=script_id, text=text))
    for code, text in native.items():
        other = Lemma(concept_id=concept.id, language_code=code, entry_kind=kind)
        session.add(other)
        session.flush()
        session.add(LemmaScript(lemma_id=other.id, script_id=1, text=text))
    session.commit()


def _symbols(board):
    return {s["key"]: s for deck in board["decks"] for g in deck["groups"] for s in g["symbols"]}


def _board(client, headers, native="en"):
    r = client.get(f"/api/v1/symbols?learning_language=jp&native_language={native}", headers=headers)
    assert r.status_code == 200, r.text
    return r.json()


def test_status(client, test_user):
    _, headers = test_user
    assert client.get("/api/v1/symbols/status?learning_language=jp", headers=headers).json() == {"has_symbols": True}
    assert client.get("/api/v1/symbols/status?learning_language=it", headers=headers).json() == {"has_symbols": False}
    assert client.get("/api/v1/symbols/status?learning_language=jp").status_code in (401, 403)


def test_board_of_a_language_without_symbols_is_404(client, test_user):
    _, headers = test_user
    r = client.get("/api/v1/symbols?learning_language=it&native_language=en", headers=headers)
    assert r.status_code == 404


def test_board_shape_and_user_state(client, test_user):
    user, headers = test_user
    with Session(engine) as session:
        ensure_lang(session, "jp")
        _card(session, user.id, "hiragana.a", bin_=2, due=True)
        _card(session, user.id, "hiragana.i", bin_=3, due=False, graduated=True)
        _card(session, user.id, "hiragana.u", bin_=0, due=True)  # a row without a bin is not in the deck
        _card(session, make_user(session, prefix="other").id, "hiragana.e", bin_=4)
    board = _board(client, headers)
    assert board["learning_language"] == "jp"
    assert [(d["key"], d["name"], d["script_code"]) for d in board["decks"]] == [
        ("hiragana", "Hiragana", "hiragana"), ("hiragana_voiced", "Hiragana: voiced", "hiragana"),
        ("hiragana_combined", "Hiragana: combined", "hiragana"), ("katakana", "Katakana", "katakana"),
        ("katakana_voiced", "Katakana: voiced", "katakana"), ("katakana_combined", "Katakana: combined", "katakana"),
    ]
    assert board["graduation_bin"] >= 1 and board["review_intervals_hours"]
    assert board["review_interval_bin_8_plus_hours"] > 0
    course = client.get("/api/v1/course?native_language=en&learning_language=jp", headers=headers).json()
    for field in ("graduation_bin", "review_intervals_hours", "review_interval_bin_8_plus_hours"):
        assert board[field] == course[field]
    first = board["decks"][0]["groups"][0]
    assert (first["key"], first["kind"]) == ("a", "basic")
    symbols = _symbols(board)
    assert symbols["hiragana.a"] == {
        "key": "hiragana.a", "symbol": "あ", "romanization": "a", "label": None, "accept": [],
            "trace_only": False,
        "silent": False, "example": {"text": "あめ", "romanization": "ame", "meaning": None, "mark": 0},
        "in_deck": True, "leitner_bin": 2, "graduated": False, "due": True,
    }
    i = symbols["hiragana.i"]
    assert (i["in_deck"], i["leitner_bin"], i["graduated"], i["due"]) == (True, 3, True, False)
    u = symbols["hiragana.u"]
    assert (u["in_deck"], u["leitner_bin"], u["due"]) == (False, 0, False)
    e = symbols["hiragana.e"]  # another user's card
    assert (e["in_deck"], e["leitner_bin"], e["graduated"], e["due"]) == (False, 0, False, False)
    sokuon = symbols["hiragana_voiced.sokuon"]
    assert sokuon["silent"] is True and sokuon["accept"] == ["つ"]
    assert symbols["hiragana.wo"]["label"] == "wo (particle o)" and symbols["hiragana.wo"]["example"] is None


def test_board_example_meanings(client, test_user):
    user, headers = test_user
    with Session(engine) as session:
        ensure_script(session, "en", script_id=1)
        ensure_script(session, "nl", script_id=1)
        ensure_japanese_scripts(session)  # kanji 12 (default), hiragana 10
        _word(session, {12: "雨", 10: "あめ"}, {"en": "rain", "nl": "regen"})
        _word(session, {12: "飴", 10: "あめ"}, {"en": "candy"})  # a homonym: the older word is taken
        _word(session, {12: "犬", 10: "いぬ"}, {"nl": "hond"})  # no English lemma
        _word(session, {12: "アパート", 10: "あぱーと"}, {"en": "apartment"})  # katakana: by kanji text
        _word(session, {12: "かわ", 10: "サラダ"}, {"en": "wrong script"})
        _word(session, {12: "馬", 10: "うま"}, {"en": "a sentence"}, kind=LemmaEntryKind.SENTENCE)
    symbols = _symbols(_board(client, headers))
    assert symbols["hiragana.a"]["example"] == {"text": "あめ", "romanization": "ame", "meaning": "rain", "mark": 0}
    assert symbols["hiragana.i"]["example"]["meaning"] is None
    assert symbols["katakana.a"]["example"] == {"text": "アパート", "romanization": "apāto", "meaning": "apartment", "mark": 0}
    assert symbols["hiragana.ka"]["example"]["meaning"] is None  # かわ only as kanji-script text
    assert symbols["katakana.sa"]["example"]["meaning"] is None  # サラダ only as hiragana-script text
    assert symbols["hiragana.u"]["example"]["meaning"] is None  # a sentence card is no word
    dutch = _symbols(_board(client, headers, native="nl"))
    assert dutch["hiragana.a"]["example"]["meaning"] == "regen"
    assert dutch["hiragana.i"]["example"]["meaning"] == "hond"


def test_board_takes_a_fixed_number_of_queries(client, test_user):
    from sqlalchemy import event

    user, _ = test_user
    with Session(engine) as session:
        ensure_script(session, "en", script_id=1)
        ensure_japanese_scripts(session)
        _word(session, {12: "雨", 10: "あめ"}, {"en": "rain"})
        _card(session, user.id, "hiragana.a")
        statements = []

        def note(conn, cursor, statement, *rest):
            statements.append(statement)

        event.listen(engine, "before_cursor_execute", note)
        try:
            board = read.board(session, user.id, "jp", "en")
        finally:
            event.remove(engine, "before_cursor_execute", note)
        assert sum(len(g.symbols) for d in board.decks for g in d.groups) > 200
        assert len([s for s in statements if "user_symbol_card" in s]) == 1
        assert len([s for s in statements if "lemma_script" in s]) == 2
        assert len(statements) <= 6, statements  # the rest: the Leitner settings


def test_audio_speaks_the_stored_symbol_only(client, test_user, monkeypatch):
    _, headers = test_user
    spoken = []
    monkeypatch.setattr(
        audio_service, "generate_audio_with_google_tts", lambda text, lang: spoken.append((text, lang)) or b"mp3"
    )
    with Session(engine) as session:
        ensure_lang(session, "jp")

    def ask(key, language="jp"):
        return client.post("/api/v1/symbols/audio", json={"learning_language": language, "key": key}, headers=headers)

    first = ask("hiragana.ka")
    assert first.status_code == 200, first.text
    assert first.json()["url"].endswith(".mp3") or ".mp3?" in first.json()["url"]
    assert ask("hiragana.ka").json() == first.json()
    assert spoken == [("か", "jp")]  # made once
    assert ask("hiragana_voiced.sokuon").status_code == 404  # silent
    assert ask("hiragana.nope").status_code == 404
    assert ask("hiragana.ka", language="it").status_code == 404
    assert ask("か").status_code == 404  # never text from the client
    assert spoken == [("か", "jp")]


def test_delete_progress(client, test_user):
    user, headers = test_user
    with Session(engine) as session:
        ensure_lang(session, "jp")
        other = make_user(session, prefix="other")
        mine = _card(session, user.id, "hiragana.a")
        _card(session, user.id, "katakana.a")
        theirs = _card(session, other.id, "hiragana.a")
        lesson = Lesson(user_id=user.id, learning_language="jp", kind="new", start_time=NOW, end_time=NOW)
        other_lesson = Lesson(user_id=other.id, learning_language="jp", kind="new", start_time=NOW, end_time=NOW)
        session.add(lesson)
        session.add(other_lesson)
        session.flush()
        for lesson_id, card_id in ((lesson.id, mine.id), (other_lesson.id, theirs.id)):
            session.add(Exercise(
                lesson_id=lesson_id, user_symbol_card_id=card_id, exercise_type="symbol_match",
                result="success", start_time=NOW, end_time=NOW,
            ))
        session.commit()
        other_id = other.id
    assert client.delete("/api/v1/symbols/progress?learning_language=it", headers=headers).status_code == 204
    with Session(engine) as session:
        assert len(session.exec(select(UserSymbolCard)).all()) == 3
    assert client.delete("/api/v1/symbols/progress?learning_language=jp", headers=headers).status_code == 204
    with Session(engine) as session:
        assert [c.user_id for c in session.exec(select(UserSymbolCard)).all()] == [other_id]
        assert len(session.exec(select(Exercise)).all()) == 1
    assert all(not s["in_deck"] for s in _symbols(_board(client, headers)).values())
