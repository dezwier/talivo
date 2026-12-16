"""The card work queue and the nightly theory_cards job (the LLM is faked)."""
import copy

from factories import ensure_lang, make_user
from sqlmodel import Session, select

from app.core.database import engine
from app.crons.jobs import theory_cards as job
from app.crons.summary import take_run_summary
from app.models.models import TheoryCard
from app.services.course_service import card_generate as gen
from app.services.course_service.card_prompt import SAMPLE_CARD
from app.services.course_service.queue import card_candidates, card_state

QUEUE_MODEL = "app.services.course_service.queue.current_model"


def _pairs(session: Session, *stems: str) -> None:
    for code, name in (("en", "English"), ("it", "Italian"), ("nl", "Dutch")):
        ensure_lang(session, code, name)
    for stem, users in stems_users(stems):
        native, learning = stem.split("-")
        for _ in range(users):
            make_user(session, lang_native=native, lang_learning=learning)


def stems_users(stems):
    return [(s.split(":")[0], int(s.split(":")[1])) for s in stems]


def _card(session, native, learning, step, cefr, *, generation=1, model=None, name=None) -> int:
    card = TheoryCard(
        native_language_code=native, learning_language_code=learning, generation=generation, step=step,
        name=name or f"syntax.{native}{learning}.g{generation}s{step}", cefr=cefr, scope="s", example="e",
        catalog_llm_model="m", content={"title": "t"} if model else None, card_llm_model=model,
    )
    session.add(card)
    session.commit()
    return card.id


def test_candidates_order(monkeypatch):
    monkeypatch.setattr(QUEUE_MODEL, lambda kind: "new")
    with Session(engine) as session:
        _pairs(session, "en-it:2", "nl-it:1")
        _card(session, "en", "it", 1, "A1", generation=1)  # an older generation: never listed
        a = {}
        for pair, native in (("en-it", "en"), ("nl-it", "nl")):
            a[pair, 1] = _card(session, native, "it", 1, "A1", generation=2)
            a[pair, 2] = _card(session, native, "it", 2, "A1", generation=2)
            a[pair, 3] = _card(session, native, "it", 3, "A2", generation=2)
            a[pair, 4] = _card(session, native, "it", 4, "A1", generation=2, model="old")
            a[pair, 5] = _card(session, native, "it", 5, "A1", generation=2, model="new")
        ensure_lang(session, "nl", "Dutch")
        other = _card(session, "en", "nl", 1, "A1", generation=1)  # nobody learns en-nl
        ids = card_candidates(session)
        assert other not in ids and a["en-it", 5] not in ids
        assert ids == [
            a["en-it", 1], a["nl-it", 1], a["en-it", 2], a["nl-it", 2],  # missing A1, pairs taking turns
            a["en-it", 3], a["nl-it", 3],  # missing A2
            a["en-it", 4], a["nl-it", 4],  # then older
        ]
        assert card_candidates(session, natives=["nl"]) == [a["nl-it", 1], a["nl-it", 2], a["nl-it", 3], a["nl-it", 4]]
        assert card_candidates(session, cefr=["a2"]) == [a["en-it", 3], a["nl-it", 3]]
        assert card_candidates(session, overwrite=True)[-2:] == [a["en-it", 5], a["nl-it", 5]]
        assert card_state(session.get(TheoryCard, a["en-it", 4]), "new") == "older"
        assert card_state(session.get(TheoryCard, a["en-it", 5]), "new") == "current"
        assert card_state(session.get(TheoryCard, a["en-it", 1]), "new") == "missing"


def _three(session) -> list[int]:
    _pairs(session, "en-it:1")
    return [_card(session, "en", "it", step, "A1", generation=1) for step in (1, 2, 3)]


def _payload() -> dict:
    data = copy.deepcopy(SAMPLE_CARD)
    data["questions"] = [
        {
            "id": f"q{i}", "type": "mcq", "kind": "theory", "prompt": f"Which {i}?", "explain": "Because.",
            "choices": [{"id": c, "text": c} for c in "abcd"], "correct_id": "a",
        }
        for i in range(5)
    ]
    return data


def _fake_llm(monkeypatch, calls, *, fail_calls):
    def call(prompt, **kwargs):
        calls.append(prompt)
        if len(calls) in fail_calls:
            return {"title": "bad"}, {}
        return _payload(), {"input_tokens": 1, "output_tokens": 1, "model_name": "fake"}

    monkeypatch.setattr(gen, "call_llm_json", call)
    monkeypatch.setattr(gen, "current_model", lambda kind: "fake-model")
    monkeypatch.setattr(QUEUE_MODEL, lambda kind: "fake-model")


def test_job_makes_cards_and_survives_a_failure(monkeypatch):
    with Session(engine) as session:
        ids = _three(session)
    calls: list[str] = []
    _fake_llm(monkeypatch, calls, fail_calls=(2, 3))
    assert job.run_cards_job() == 0
    with Session(engine) as session:
        cards = [session.get(TheoryCard, i) for i in ids]
    assert [c.content is not None for c in cards] == [True, False, True]
    assert len(calls) == 4  # two tries on the second card
    assert "made 2, failed 1" in take_run_summary()


def test_job_survives_any_error(monkeypatch):
    with Session(engine) as session:
        ids = _three(session)
    boom = {"n": 0}

    def explode(session, card):
        boom["n"] += 1
        if boom["n"] == 1:
            raise RuntimeError("model down")
        card.content = {"title": "t"}
        card.card_llm_model = "m"
        session.add(card)
        return {}

    monkeypatch.setattr(job, "generate_card", explode)
    assert job.run_cards_job() == 1
    with Session(engine) as session:
        assert [session.get(TheoryCard, i).content is not None for i in ids] == [False, True, True]


def test_job_respects_ids_and_max(monkeypatch):
    with Session(engine) as session:
        ids = _three(session)
    seen: list[int] = []

    def fake(session, card):
        seen.append(card.id)
        return {}

    monkeypatch.setattr(job, "generate_card", fake)
    assert job.run_cards_job(ids=[ids[2], ids[0], ids[1]], max_cards=2) == 0
    assert seen == [ids[2], ids[0]]
    seen.clear()
    done = []
    assert job.run_items_job([ids[1]], on_item=done.append) == 0
    assert seen == [ids[1]] and done == [True]
    seen.clear()
    assert job.run_cards_job(pairs=["nl-it"]) == 0 and seen == []
    assert job.run_cards_job(pairs=["en-it"], max_cards=1) == 0 and seen == [ids[0]]


def test_catalog_items_job_makes_the_stems_that_still_need_one(monkeypatch):
    from app.crons.jobs import course_catalog

    made: list[str] = []
    monkeypatch.setattr(course_catalog, "_make_pair", lambda session, pair, dry_run: made.append(pair.stem))
    with Session(engine) as session:
        _three(session)
        _card(session, "nl", "it", 1, "A1")  # nl-it already has a generation (same model: not older)
    monkeypatch.setattr("app.services.course_service.queue.current_model", lambda kind: "m")
    done: list[bool] = []
    assert course_catalog.run_items_job(["nl-it", "en-fr"], on_item=done.append) == 0
    assert made == ["en-fr"] and done == [True]


def _set(card_id: int, **values) -> None:
    with Session(engine) as session:
        card = session.get(TheoryCard, card_id)
        for key, value in values.items():
            setattr(card, key, value)
        session.add(card)
        session.commit()


def test_pinned_older_generation_is_still_made(monkeypatch):
    from app.models.models import UserCourse

    monkeypatch.setattr(QUEUE_MODEL, lambda kind: "new")
    with Session(engine) as session:
        _pairs(session, "en-it:1")
        old = [_card(session, "en", "it", step, "A1", generation=1) for step in (1, 2)]
        _set(old[1], content={"title": "t"}, card_llm_model="new")  # made
        new = [_card(session, "en", "it", step, "A1", generation=2) for step in (1, 2)]
        assert card_candidates(session) == new  # nobody follows generation 1
        user = make_user(session, lang_native="en", lang_learning="it")
        session.add(UserCourse(user_id=user.id, native_language_code="en", learning_language_code="it", generation=1))
        session.commit()
        assert card_candidates(session) == [old[0], new[0], new[1]]  # same keys: by step, both generations


def test_failed_cards_go_last_for_a_week(monkeypatch):
    from datetime import datetime, timedelta

    monkeypatch.setattr(QUEUE_MODEL, lambda kind: "new")
    with Session(engine) as session:
        ids = _three(session)
    _set(ids[0], card_failed_at=datetime.utcnow() - timedelta(days=1))
    _set(ids[1], card_failed_at=datetime.utcnow() - timedelta(days=8))
    with Session(engine) as session:
        assert card_candidates(session) == [ids[1], ids[2], ids[0]]


def test_job_notes_and_clears_failures(monkeypatch):
    with Session(engine) as session:
        ids = _three(session)
    calls: list[str] = []
    _fake_llm(monkeypatch, calls, fail_calls=(1, 2))  # the first card fails twice
    assert job.run_cards_job() == 0
    with Session(engine) as session:
        failed = [session.get(TheoryCard, i).card_failed_at for i in ids]
    assert failed[0] is not None and failed[1:] == [None, None]
    _fake_llm(monkeypatch, [], fail_calls=())
    assert job.run_cards_job(ids=[ids[0]]) == 0
    with Session(engine) as session:
        card = session.get(TheoryCard, ids[0])
        assert card.content is not None and card.card_failed_at is None


def test_admin_run_skips_cards_made_meanwhile_and_zero_max_makes_none(monkeypatch):
    with Session(engine) as session:
        ids = _three(session)
    _set(ids[0], content={"title": "t"}, card_llm_model="now")
    _set(ids[1], content={"title": "t"}, card_llm_model="old")
    monkeypatch.setattr(QUEUE_MODEL, lambda kind: "now")
    seen: list[int] = []
    monkeypatch.setattr(job, "generate_card", lambda session, card: seen.append(card.id) or {})
    done: list[bool] = []
    assert job.run_items_job(ids, on_item=done.append) == 0
    assert seen == [ids[1], ids[2]] and done == [True, True, True]
    assert "skipped 1" in take_run_summary()
    seen.clear()
    assert job.run_cards_job(max_cards=0) == 0 and seen == []
