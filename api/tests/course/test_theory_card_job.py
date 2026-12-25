"""The card work queue and the nightly theory_card job (the LLM is faked)."""
import copy
import threading

import pytest
from factories import ensure_lang, make_user
from sqlmodel import Session

from app.core.database import engine
from app.crons.jobs import theory_card as job
from app.crons.summary import take_run_summary
from app.models.models import Language, TheoryCard
from app.models.user_theory_card import UserTheoryCard
from app.services.course_service import card_generate as gen
from app.services.course_service.card_generate import BatchResult
from app.services.course_service.card_prompt import SAMPLE_CARD
from app.services.course_service.queue import (
    MISSING_MODEL,
    card_candidates,
    card_state,
    course_coverage,
)


@pytest.fixture(autouse=True)
def _one_call_at_a_time(monkeypatch):
    """The fakes answer in the order of the calls; the tests of several at once set it back."""
    monkeypatch.setattr(job, "PARALLEL_CALLS", 1)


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
        # Every user of a pair is in A1; nobody reached A2 yet: its cards follow what users have,
        # with the pairs no user has (the job), and are left out with users_only.
        a1 = [a["en-it", 1], a["en-it", 2], a["en-it", 4], a["nl-it", 1], a["nl-it", 2], a["nl-it", 4]]
        assert card_candidates(session) == a1
        assert card_candidates(session, users_only=False) == [*a1, other, a["en-it", 3], a["nl-it", 3]]
        assert {(r.stem, r.cefr): r.level_users for r in course_coverage(session) if r.stem != "en-nl"} == {
            ("en-it", "A1"): 2, ("en-it", "A2"): 0, ("nl-it", "A1"): 1, ("nl-it", "A2"): 0,
        }
        # A user of each pair has an A2 card in their deck: A2 is a level with users.
        for pair in ("en-it", "nl-it"):
            session.add(UserTheoryCard(user_id=make_user(session).id, theory_card_id=a[pair, 3]))
        session.commit()
        ids = card_candidates(session)
        assert other not in ids and a["en-it", 5] not in ids
        assert ids == [
            # The level with most users first (en-it A1 has two): missing, then older
            a["en-it", 1], a["en-it", 2], a["en-it", 4],
            # One user each: A1 first (missing, then older), then A2, the busier pair first
            a["nl-it", 1], a["nl-it", 2], a["nl-it", 4],
            a["en-it", 3], a["nl-it", 3],
        ]
        # The table's rows stand as the job gets to them; a pair and level nobody has last.
        assert [(r.stem, r.cefr) for r in sorted(course_coverage(session), key=lambda r: r.order)] == [
            ("en-it", "A1"), ("nl-it", "A1"), ("en-it", "A2"), ("nl-it", "A2"), ("en-nl", "A1"),
        ]
        # Without users_only (the job) also a pair no user has, after all the user pairs' cards.
        assert card_candidates(session, users_only=False) == [*ids, other]
        assert card_candidates(session, natives=["nl"]) == [a["nl-it", 1], a["nl-it", 2], a["nl-it", 4], a["nl-it", 3]]
        assert card_candidates(session, cefr=["a2"]) == [a["en-it", 3], a["nl-it", 3]]
        # The model filter: only missing cards, only one model's, never the current model's.
        assert card_candidates(session, model=MISSING_MODEL) == [i for i in ids if i not in (a["en-it", 4], a["nl-it", 4])]
        older_model = session.get(TheoryCard, a["en-it", 4]).card_llm_model
        assert card_candidates(session, model=older_model) == [a["en-it", 4], a["nl-it", 4]]
        assert card_candidates(session, model="new") == []
        assert card_state(session.get(TheoryCard, a["en-it", 4]), "new") == "older"
        assert card_state(session.get(TheoryCard, a["en-it", 5]), "new") == "current"
        assert card_state(session.get(TheoryCard, a["en-it", 1]), "new") == "missing"


def test_candidates_tie_in_users_goes_to_more_speakers(monkeypatch):
    monkeypatch.setattr(QUEUE_MODEL, lambda kind: "new")
    with Session(engine) as session:
        _pairs(session, "en-it:1", "nl-it:1")
        for code, n in (("en", 1_500_000_000), ("it", 68_000_000), ("nl", 25_000_000)):
            session.get(Language, code).speakers = n
        session.commit()
        nl = _card(session, "nl", "it", 1, "A1")
        en = _card(session, "en", "it", 1, "A1")
        assert card_candidates(session) == [en, nl]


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
    assert job.run_cards_job(batch=1) == 0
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
    assert job.run_cards_job(batch=1) == 1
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
    assert job.run_cards_job(ids=[ids[2], ids[0], ids[1]], max_cards=2, batch=1) == 0
    assert seen == [ids[0], ids[2]]  # one pair and level: in step order
    seen.clear()
    done = []
    assert job.run_items_job([ids[1]], on_item=done.append) == 0
    assert seen == [ids[1]] and done == [True]
    seen.clear()
    assert job.run_cards_job(pairs=["nl-it"]) == 0 and seen == []
    assert job.run_cards_job(pairs=["en-it"], max_cards=1) == 0 and seen == [ids[0]]


def test_catalog_items_job_makes_the_stems_that_still_need_one(monkeypatch):
    from app.crons.jobs import theory_catalog

    made: list[str] = []
    monkeypatch.setattr(
        theory_catalog, "_process_pair", lambda session, pair, dry_run, preserve=False: made.append(pair.stem)
    )
    with Session(engine) as session:
        _three(session)
        _card(session, "nl", "it", 1, "A1")  # nl-it already has a generation (same model: not older)
    monkeypatch.setattr("app.services.course_service.queue.current_model", lambda kind: "m")
    monkeypatch.setattr("app.services.course_service.queue.fits_levels", lambda counts: True)
    done: list[bool] = []
    assert theory_catalog.run_items_job(["nl-it", "en-fr"], on_item=done.append) == 0
    assert made == ["en-fr"] and done == [True]
    # a latest generation that is not 100 per level (nl-it's one card) is made again
    monkeypatch.undo()
    monkeypatch.setattr(
        theory_catalog, "_process_pair", lambda session, pair, dry_run, preserve=False: made.append(pair.stem)
    )
    monkeypatch.setattr("app.services.course_service.queue.current_model", lambda kind: "m")
    made.clear()
    assert theory_catalog.run_items_job(["nl-it"]) == 0
    assert made == ["nl-it"]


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
        # A made card of the older generation is never made again, whatever made it:
        _set(old[1], card_llm_model="old")
        assert card_candidates(session) == [old[0], new[0], new[1]]
        assert card_candidates(session, stale_prompts=True) == [old[0], new[0], new[1]]
        _set(new[1], content={"title": "t"}, card_llm_model="old")  # the newest generation's is
        assert card_candidates(session) == [old[0], new[0], new[1]]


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
    assert job.run_cards_job(batch=1) == 0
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
    def batch(session, cards):
        seen.extend(c.id for c in cards)
        return BatchResult(made=[c.id for c in cards])

    monkeypatch.setattr(job, "generate_batch", batch)
    done: list[bool] = []
    assert job.run_items_job(ids, on_item=done.append) == 0
    assert seen == [ids[1], ids[2]] and done == [True, True, True]
    assert "skipped 1" in take_run_summary()
    seen.clear()
    assert job.run_cards_job(max_cards=0) == 0 and seen == []


def _batch_llm(monkeypatch, replies: list, calls: list) -> None:
    """A fake model: a batch prompt gets the next reply (a dict, or an exception raised); a single
    card prompt gets a valid card."""
    def call(prompt, **kwargs):
        calls.append("batch" if "THE CARDS TO WRITE" in prompt else "single")
        if calls[-1] == "single":
            return _payload(), {"total_tokens": 10}
        reply = replies.pop(0)
        if isinstance(reply, Exception):
            raise reply
        return reply, {"total_tokens": 30, "cost_usd": 0.03}

    monkeypatch.setattr(gen, "call_llm_json", call)
    monkeypatch.setattr(gen, "current_model", lambda kind: "fake-model")
    monkeypatch.setattr(QUEUE_MODEL, lambda kind: "fake-model")


def _made(ids: list[int]) -> list[bool]:
    with Session(engine) as session:
        return [session.get(TheoryCard, i).content is not None for i in ids]


def test_job_makes_a_batch_of_three_in_one_call(monkeypatch, capsys):
    with Session(engine) as session:
        ids = _three(session)
    calls: list[str] = []
    _batch_llm(monkeypatch, [{str(step): _payload() for step in (1, 2, 3)}], calls)
    assert job.run_cards_job() == 0
    assert calls == ["batch"] and _made(ids) == [True, True, True]
    out = capsys.readouterr().out
    assert "3 made, 0 to make alone" in out and "OK [3]" in out and "cost=$0.010000" in out
    assert "made 3, failed 0" in take_run_summary()


def test_job_makes_an_invalid_batch_card_alone(monkeypatch):
    with Session(engine) as session:
        ids = _three(session)
    bad = _payload()
    bad["key"] = "`too long for a key`"
    calls: list[str] = []
    _batch_llm(monkeypatch, [{"1": _payload(), "2": bad, "3": _payload()}], calls)
    assert job.run_cards_job() == 0
    assert calls == ["batch", "single"] and _made(ids) == [True, True, True]
    assert "made 3, failed 0" in take_run_summary()


def test_job_notes_every_card_of_a_failed_batch_call_and_goes_on(monkeypatch, capsys):
    with Session(engine) as session:
        ids = _three(session)
        a2 = [_card(session, "en", "it", step, "A2") for step in (4, 5)]
        # Someone reached A2: the job makes a level only where users are.
        session.add(UserTheoryCard(user_id=make_user(session).id, theory_card_id=a2[0]))
        session.commit()
    calls: list[str] = []
    _batch_llm(monkeypatch, [ValueError("no JSON"), {"4": _payload(), "5": _payload()}], calls)
    assert job.run_cards_job() == 1
    assert calls == ["batch", "batch"]
    assert _made(ids) == [False, False, False] and _made(a2) == [True, True]
    with Session(engine) as session:
        assert all(session.get(TheoryCard, i).card_failed_at is not None for i in ids)
    assert capsys.readouterr().out.count("batch call ValueError: no JSON") == 3
    assert "made 2, failed 3" in take_run_summary()


def test_the_job_never_makes_a_level_or_pair_no_user_is_in(monkeypatch):
    with Session(engine) as session:
        ids = _three(session)
        a2 = _card(session, "en", "it", 4, "A2")  # nobody reached A2
        other = _card(session, "nl", "it", 1, "A1")  # nobody has nl-it
        assert job._work(session, pairs=None, native=None, learning=None, cefr=None) == ids
        # A pair named one by one (the admin's row) is taken whole.
        assert job._work(session, pairs=["nl-it"], native=None, learning=None, cefr=None) == [other]
        assert a2 not in job._work(session, pairs=None, native="en", learning="it", cefr=None)


def test_batches_group_by_pair_and_level_in_step_order(monkeypatch):
    with Session(engine) as session:
        _pairs(session, "en-it:1", "nl-it:1")
        en = [_card(session, "en", "it", step, "A1") for step in (1, 2, 3)]
        nl = [_card(session, "nl", "it", step, "A1") for step in (1, 2)]
        en_a2 = _card(session, "en", "it", 4, "A2")
        work = [nl[1], en[2], en_a2, en[0], nl[0], en[1], 999999]
        assert job.group_batches(session, work, 2) == [[nl[0], nl[1]], [en[0], en[1]], [en[2]], [en_a2], [999999]]


def test_batch_is_capped_at_25(monkeypatch, capsys):
    assert job.batch_size(30) == 25 and job.batch_size(0) == 1 and job.batch_size(None) == job.DEFAULT_BATCH
    with Session(engine) as session:
        _pairs(session, "en-it:1")
        for step in range(1, 31):
            _card(session, "en", "it", step, "A1")
    sizes: list[int] = []
    monkeypatch.setattr(QUEUE_MODEL, lambda kind: "fake-model")
    def batch(session, cards):
        sizes.append(len(cards))
        return BatchResult(made=[c.id for c in cards])

    monkeypatch.setattr(job, "generate_batch", batch)
    assert job.run_cards_job(batch=30, max_cards=None) == 0
    assert sizes == [25, 5]
    assert "--batch 30 is capped at 25" in capsys.readouterr().out


def test_job_makes_a_card_left_out_of_the_batch_with_both_tries(monkeypatch):
    with Session(engine) as session:
        ids = _three(session)
    prompts: list[str] = []
    answers = [{"1": _payload(), "3": _payload()}, {"title": "bad"}, _payload()]

    def call(prompt, **kwargs):
        prompts.append(prompt)
        return answers.pop(0), {}

    monkeypatch.setattr(gen, "call_llm_json", call)
    monkeypatch.setattr(gen, "current_model", lambda kind: "fake-model")
    monkeypatch.setattr(QUEUE_MODEL, lambda kind: "fake-model")
    assert job.run_cards_job() == 0
    assert _made(ids) == [True, True, True]
    assert len(prompts) == 3  # the batch, then step 2 alone: a first try without a repair note, a second
    assert "Your card was rejected" not in prompts[1] and "Your card was rejected" in prompts[2]


def test_job_says_why_each_card_is_made_alone_and_the_shape_of_a_useless_reply(monkeypatch, capsys):
    with Session(engine) as session:
        ids = _three(session)
    bad = _payload()
    bad["title"] = "The sound of `š`"
    calls: list[str] = []
    _batch_llm(monkeypatch, [{"1": bad, "9": _payload()}], calls)
    assert job.run_cards_job() == 0
    out = capsys.readouterr().out
    assert "step=1" in out and "alone: title has backticks" in out
    assert out.count("alone: missing from the reply") == 2
    assert "BATCH reply had no usable card: object of 2 keys: 1, 9" in out
    assert _made(ids) == [True, True, True]


def test_a_cancelled_run_lists_no_card_it_does_not_make(monkeypatch, capsys):
    from app.crons.prefill_controls import PrefillRunContext

    with Session(engine) as session:
        ids = _three(session)
    calls: list[str] = []
    _batch_llm(monkeypatch, [{"1": _payload()}], calls)
    stop = {"now": False}

    def batch_then_stop(session, cards):
        result = gen.generate_batch(session, cards)
        stop["now"] = True
        return result

    monkeypatch.setattr(job, "generate_batch", batch_then_stop)
    ctx = PrefillRunContext(should_cancel=lambda: stop["now"])
    assert job.run_cards_job(ctx=ctx) == 0
    out = capsys.readouterr().out
    assert calls == ["batch"] and "alone:" not in out
    assert _made(ids) == [True, False, False]


def test_batches_and_cards_made_alone_run_at_once(monkeypatch):
    from app.services.generation_models import using_model, writer

    monkeypatch.setattr(job, "PARALLEL_CALLS", 4)
    with Session(engine) as session:
        _pairs(session, "en-it:1")
        ids = [_card(session, "en", "it", step, "A1") for step in range(1, 9)]
    batches, singles = threading.Barrier(4, timeout=10), threading.Barrier(4, timeout=10)
    writers: set[str] = set()

    def batch(session, cards):  # passes only when four calls are in it together
        batches.wait()
        writers.add(writer("theory_card"))
        return BatchResult(made=[cards[0].id], retry={cards[1].id: ["too long"]})

    def single(session, card, problems):
        singles.wait()
        writers.add(writer("theory_card"))
        return {}

    monkeypatch.setattr(job, "generate_batch", batch)
    monkeypatch.setattr(job, "generate_card", single)
    done: list[bool] = []
    from app.crons.prefill_controls import PrefillRunContext

    with using_model("theory_card", "gpt-6-luna"):
        assert job.run_cards_job(ids=ids, batch=2, ctx=PrefillRunContext(on_item=done.append)) == 0
    assert done == [True] * 8 and writers == {"gpt-6-luna"}
    assert "made 8, failed 0" in take_run_summary()


def test_a_long_call_keeps_asking_and_a_cancel_starts_no_other(monkeypatch, capsys):
    """An admin run renews its lease when it asks whether to stop."""
    from app.crons.prefill_controls import PrefillRunContext

    monkeypatch.setattr(job, "POLL_SECONDS", 0.01)
    with Session(engine) as session:
        ids = _three(session)
    asked = threading.Event()
    calls = {"asked": 0, "made": 0}

    def should_cancel():
        calls["asked"] += 1
        if calls["asked"] > 5:
            asked.set()
        return calls["asked"] > 5

    def single(session, card):
        calls["made"] += 1
        assert asked.wait(10)
        return {}

    monkeypatch.setattr(job, "generate_card", single)
    assert job.run_cards_job(ids=ids, batch=1, ctx=PrefillRunContext(should_cancel=should_cancel)) == 0
    assert calls["made"] == 1 and "Cancelled." in capsys.readouterr().out
    assert "made 1, failed 0" in take_run_summary()


def test_prompt_filter_separates_catalog_and_card(monkeypatch):
    from app.llm_config.versions import card_version
    from app.services.course_service.queue import catalog_pairs, course_coverage

    monkeypatch.setattr(QUEUE_MODEL, lambda kind: "m")
    with Session(engine) as session:
        _pairs(session, "en-it:1")
        first = _card(session, "en", "it", 1, "A1", model="m")
        second = _card(session, "en", "it", 2, "A1", model="m")
        third = _card(session, "en", "it", 3, "A1")
        session.get(TheoryCard, first).card_prompt_version = "old"
        session.get(TheoryCard, second).card_prompt_version = card_version()
        session.commit()
        assert card_candidates(session, prompt_filter="outdated") == [first]
        # The admin's buttons: the missing card, then the current model's stale one; not the fresh one.
        assert card_candidates(session, stale_prompts=True) == [third, first]
        assert card_candidates(session) == [third]
        assert card_candidates(session, stale_prompts=True, model=MISSING_MODEL) == [third]
        assert not card_candidates(session, prompt_filter="untracked")
        assert not catalog_pairs(session, prompt_filter="outdated")
        row = course_coverage(session)[0]
        assert row.catalog_prompt_status == "untracked"
        assert row.card_prompt_models == {"current": {"m": 1}, "outdated": {"m": 1}}
