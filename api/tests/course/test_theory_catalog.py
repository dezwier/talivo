"""The course catalog: its prompt, the check of an answer, the job and its queue."""
from datetime import datetime, timedelta

import pytest
from factories import ensure_lang, make_user
from sqlmodel import Session, select

from app.core.database import engine
from app.crons.jobs import theory_catalog as job
from app.models.models import (
    CourseCatalogFailure,
    Exercise,
    Language,
    Lesson,
    TheoryCard,
    TheoryQuestion,
    UserCourse,
    UserTheoryCard,
)
from app.services.course_service.catalog_prompt import (
    LEVEL_COUNTS,
    build_course_catalog_prompt,
    features_from_llm_payload,
    level_entries,
    place_after,
)
from app.services.course_service.catalog_store import latest_generation
from app.services.course_service.queue import catalog_pairs


def _prompt(level="A1", count=100, earlier=(), level_names=None):
    return build_course_catalog_prompt(
        native_name="English", learning_name="Italian", level=level, count=count,
        earlier_names=list(earlier), level_names=level_names,
    )


def test_every_level_is_a_pack_of_100():
    assert LEVEL_COUNTS == dict.fromkeys(("A1", "A2", "B1", "B2", "C1", "C2"), 100)


def test_catalog_prompt_per_level():
    a1 = _prompt()
    for text in ("atomic", "260", "2–4 rows", "exactly 100 cards for A1", "introduction cards",
                 "none: this is the first level", "- repetition:", '"drill"', '"repetition":"once"',
                 "speakers of English get wrong"):
        assert text in a1
    assert '"after"' not in a1
    b1 = _prompt("B1", earlier=["a.b", "c.d"])
    assert "a.b, c.d" in b1 and "introduction cards" not in b1
    assert "C2 is literary" in _prompt("C2")
    topup = _prompt("B2", level_names=["syntax.x.one", "syntax.x.two"])
    for text in ("B2 already has these 2 cards", "syntax.x.one, syntax.x.two", "exactly 98 MORE B2 cards",
                 "exactly 100", '"after":"..."', "- after:"):
        assert text in topup
    for text in (a1, b1, topup):
        for token in ("{level}", "{count}", "{most}", "{native_name}", "{learning_name}", "{earlier_names}",
                      "{level_rules}", "{task}", "{after_rule}", "{after_field}", "{have}", "{missing}",
                      "{level_names}"):
            assert token not in text


def test_catalog_prompt_leaves_symbols_and_words_to_their_cards():
    kwargs = dict(native_name="English", learning_name="Japanese", level="A1", count=100, earlier_names=[])
    with_decks = build_course_catalog_prompt(**kwargs, symbol_decks=["Hiragana", "Katakana"])
    assert "in these decks: Hiragana, Katakana" in with_decks and "one letter" not in with_decks
    plain = build_course_catalog_prompt(**kwargs)
    assert "Symbol cards" not in plain and "one letter\n  group" in plain
    for text in (with_decks, plain):
        assert "Word cards teach vocabulary" in text and "sound script only" in text
        assert "{symbols}" not in text and "{decks}" not in text


def _feat(name, description="Una regola.", example="Io parlo.", cefr="B2", after=None):
    row = {"name": name, "description": description, "example": example, "cefr": cefr}
    if after is not None:
        row["after"] = after
    return row


def test_level_entries():
    features = [_feat(f"syntax.topic.p{i}") for i in range(10)]
    features += [_feat("syntax.topic.p0"), _feat("Bad Name"), _feat("syntax.topic.empty", description=""),
                 _feat("syntax.topic.taken"), _feat("syntax.topic.later", after="Syntax.Topic.P3")]
    out, skipped = level_entries(features, level="A2", taken={"syntax.topic.taken"})
    assert [e[0] for e in out] == [f"syntax.topic.p{i}" for i in range(10)] + ["syntax.topic.later"]
    assert {e[3] for e in out} == {"A2"}
    assert out[0] == ("syntax.topic.p0", "Una regola.", "Io parlo.", "A2", "", None)
    assert out[-1][4] == "syntax.topic.p3"
    assert len(skipped) == 4


def test_level_entries_repetition():
    rows = [_feat("syntax.r.drill"), _feat("syntax.r.once"), _feat("syntax.r.odd"), _feat("syntax.r.none")]
    for row, value in zip(rows, ("Drill", " once ", "often", None)):
        if value is not None:
            row["repetition"] = value
    out, _skipped = level_entries(rows, level="A1", taken=set())
    assert [e[5] for e in out] == ["drill", "once", None, None]


def test_place_after():
    names = ["a.x.one", "a.x.two", "a.x.three"]
    added = [("n.y.first", ""), ("n.y.after_two", "a.x.two"), ("n.y.after_two_b", "a.x.two"),
             ("n.y.after_new", "n.y.after_two"), ("n.y.lost", "nowhere.at.all"), ("n.y.first_b", "")]
    assert place_after(names, added) == [
        "n.y.first", "n.y.first_b", "a.x.one", "a.x.two", "n.y.after_two", "n.y.after_new",
        "n.y.after_two_b", "a.x.three", "n.y.lost",
    ]
    loop = [("n.z.a", "n.z.b"), ("n.z.b", "n.z.a"), ("n.z.self", "n.z.self")]
    out = place_after(["a.x.one"], loop)
    assert out[0] == "a.x.one" and sorted(out[1:]) == ["n.z.a", "n.z.b", "n.z.self"]


def test_features_from_llm_payload_shapes():
    row = {"name": "syntax.a.b", "description": "d", "example": "e"}
    assert features_from_llm_payload({"features": [row, "junk"]}) == [row]
    assert features_from_llm_payload([row]) == [row]
    assert features_from_llm_payload({"features": {"syntax.a.b": {"description": "d"}}}) == [
        {"description": "d", "name": "syntax.a.b"}
    ]
    with pytest.raises(ValueError):
        features_from_llm_payload({"features": "nope"})
    with pytest.raises(ValueError):
        features_from_llm_payload("nope")


def test_level_entries_normalises_names():
    out, _skipped = level_entries(
        [_feat("Morpho.Article.Definite Lo"), _feat("lexicon.numbers.1_to_10")], level="A1", taken=set(),
    )
    assert [e[0] for e in out] == ["morphology.article.definite_lo", "lexicon_semantics.numbers.1_to_10"]


def _level_of(prompt: str) -> str:
    return prompt.split("you plan its ")[1].split(" ")[0]


def _have(prompt: str) -> list[str]:
    """The level's cards a top-up prompt lists ([] for a whole-level prompt)."""
    marker = " cards, in path order:\n"
    if marker not in prompt:
        return []
    return prompt.split(marker)[1].split("\n")[0].split(", ")


def _fake(calls, *, sizes=None, after=""):
    """Answers every call with the cards the level lacks (``sizes``: per level, the answers' sizes in
    turn; a size past the list is the level's whole lack), each new card ``after`` the given name."""
    def fake(**kwargs):
        calls.append(kwargs)
        level = _level_of(kwargs["prompt"])
        have = _have(kwargs["prompt"])
        turn = sum(1 for c in calls if _level_of(c["prompt"]) == level) - 1
        plan = (sizes or {}).get(level, [])
        n = plan[turn] if turn < len(plan) else LEVEL_COUNTS[level] - len(have)
        return {"features": [_feat(f"syntax.{level.lower()}.c{turn}p{i}", description=f"d {level} {turn} {i}",
                                   cefr="A1", after=after if have else None) for i in range(n)]}, {}
    return fake


def _pair(session):
    ensure_lang(session, "en", "English")
    ensure_lang(session, "it", "Italian")
    session.commit()


def _rows(**where):
    with Session(engine) as session:
        query = select(TheoryCard).order_by(TheoryCard.generation, TheoryCard.step)
        for key, value in where.items():
            query = query.where(getattr(TheoryCard, key) == value)
        return session.exec(query).all()


def _per_level(rows):
    counts = {}
    for r in rows:
        counts[r.cefr] = counts.get(r.cefr, 0) + 1
    return counts


def test_job_stores_a_generation_of_100_per_level(monkeypatch):
    calls = []
    monkeypatch.setattr(job, "call_llm_json", _fake(calls))
    monkeypatch.setattr(job, "current_model", lambda kind: "model-x")
    with Session(engine) as session:
        _pair(session)
    assert job.run_catalog_job(pairs=["en-it"]) == 0
    assert len(calls) == 6
    assert calls[0]["feature"] == "theory_catalog" and calls[0]["slow"] is True
    assert "syntax.a1.c0p0" in calls[1]["prompt"]
    rows = _rows()
    assert len(rows) == 600 and {r.generation for r in rows} == {1}
    assert [r.step for r in rows] == list(range(1, 601))
    assert _per_level(rows) == dict.fromkeys(LEVEL_COUNTS, 100)
    assert [r.cefr for r in rows[:100]] == ["A1"] * 100 and rows[100].cefr == "A2" and rows[-1].cefr == "C2"
    assert rows[0].scope == "d A1 0 0" and rows[0].catalog_llm_model == "model-x" and rows[0].content is None


def test_a_short_level_is_asked_for_what_it_lacks_and_a_long_one_is_cut(monkeypatch):
    calls = []
    # B2: 60, then 30 put after its 5th card, then the last 10; C1: 130 (cut to 100)
    monkeypatch.setattr(job, "call_llm_json", _fake(calls, sizes={"B2": [60, 30], "C1": [130]},
                                                    after="syntax.b2.c0p4"))
    with Session(engine) as session:
        _pair(session)
    assert job.run_catalog_job(pairs=["en-it"]) == 0
    b2 = [c["prompt"] for c in calls if _level_of(c["prompt"]) == "B2"]
    assert len(b2) == 3 and "exactly 40 MORE B2 cards" in b2[1] and "exactly 10 MORE B2 cards" in b2[2]
    assert len(_have(b2[2])) == 90
    rows = _rows()
    assert _per_level(rows) == dict.fromkeys(LEVEL_COUNTS, 100)
    names = [r.name for r in rows if r.cefr == "B2"]  # each answer right after the card it names
    assert names[:16] == ([f"syntax.b2.c0p{i}" for i in range(5)] + [f"syntax.b2.c2p{i}" for i in range(10)]
                          + ["syntax.b2.c1p0"])
    assert [r.name for r in rows if r.cefr == "C1"][-1] == "syntax.c1.c0p99"


def test_job_skips_a_pair_with_a_generation(monkeypatch):
    calls = []
    monkeypatch.setattr(job, "call_llm_json", _fake(calls))
    monkeypatch.setattr(job, "current_model", lambda kind: "model-x")
    monkeypatch.setattr("app.services.course_service.queue.current_model", lambda kind: "model-x")
    with Session(engine) as session:
        _pair(session)
    job.run_catalog_job(pairs=["en-it"])
    calls.clear()
    job.run_catalog_job(pairs=["en-it"])
    assert calls == []
    job.run_catalog_job(pairs=["en-it"], older=True)
    assert calls == []  # same model
    monkeypatch.setattr(job, "current_model", lambda kind: "model-y")
    monkeypatch.setattr("app.services.course_service.queue.current_model", lambda kind: "model-y")
    job.run_catalog_job(pairs=["en-it"], older=True)
    assert len(calls) == 6
    rows = _rows()
    with Session(engine) as session:
        assert latest_generation(session, native="en", learning="it") == 2
    assert len(rows) == 1200 and {r.generation for r in rows if r.catalog_llm_model == "model-x"} == {1}


def test_a_level_still_short_after_four_calls_skips_the_pair(monkeypatch):
    calls = []
    monkeypatch.setattr(job, "call_llm_json", _fake(calls, sizes={"B2": [3] * 8}))
    with Session(engine) as session:
        _pair(session)
        ensure_lang(session, "nl", "Dutch")
        session.commit()
    assert job.run_catalog_job(pairs=["en-it", "nl-it"], max_pairs=0) == 1
    b2 = [c for c in calls if _level_of(c["prompt"]) == "B2"]
    assert len(b2) == 8  # four calls per pair
    assert _rows() == []
    with Session(engine) as session:
        failures = session.exec(select(CourseCatalogFailure)).all()
        assert {(f.native_language_code, f.learning_language_code) for f in failures} == {("en", "it"), ("nl", "it")}
    assert len([c for c in calls if _level_of(c["prompt"]) == "A1"]) == 2  # the second pair was tried
    monkeypatch.setattr(job, "call_llm_json", _fake(calls))  # the next night the model behaves
    assert job.run_catalog_job(pairs=["en-it"]) == 0
    with Session(engine) as session:
        failures = session.exec(select(CourseCatalogFailure)).all()
        assert [(f.native_language_code, f.learning_language_code) for f in failures] == [("nl", "it")]


def _old_catalog(session, sizes, *, generation=1, model="old-model"):
    """A generation of the old sizes: ``sizes`` cards per level, in level order."""
    step = 0
    for level, n in sizes.items():
        for i in range(n):
            step += 1
            session.add(TheoryCard(
                native_language_code="en", learning_language_code="it", generation=generation, step=step,
                name=f"old.{level.lower()}.p{i}", cefr=level, scope=f"s {level} {i}", example="e",
                catalog_llm_model=model,
                **({"content": {"made": True}, "card_llm_model": "card-model"} if i == 0 else {}),
            ))
    session.commit()


def test_an_old_catalog_not_100_per_level_is_made_again_from_scratch(monkeypatch):
    calls = []
    monkeypatch.setattr(job, "call_llm_json", _fake(calls))
    monkeypatch.setattr(job, "current_model", lambda kind: "new-model")  # another model: the old one stays
    monkeypatch.setattr("app.services.course_service.queue.current_model", lambda kind: "new-model")
    with Session(engine) as session:
        _pair(session)
        user = make_user(session)
        _old_catalog(session, {"A1": 92, "A2": 91, "B1": 95, "B2": 74, "C1": 58, "C2": 44})
        session.add(UserCourse(user_id=user.id, native_language_code="en", learning_language_code="it",
                               generation=1))
        session.commit()
        before = {(r.id, r.cefr, r.step) for r in _rows(generation=1)}
        assert [p.stem for p in catalog_pairs(session, among=[job.parse_pair_stem("en-it")])] == ["en-it"]
    assert job.run_catalog_job(pairs=["en-it"]) == 0
    assert len(calls) == 6 and all(_have(c["prompt"]) == [] for c in calls)  # whole levels, from scratch
    assert {(r.id, r.cefr, r.step) for r in _rows(generation=1)} == before  # the pinned one stays as it was
    new = _rows(generation=2)
    assert _per_level(new) == dict.fromkeys(LEVEL_COUNTS, 100) and [r.step for r in new] == list(range(1, 601))
    calls.clear()
    assert job.run_catalog_job(pairs=["en-it"]) == 0  # the latest is 100 per level: nothing more
    assert calls == []


def _learner_on(session, generation: int):
    """A learner pinned to ``generation`` of en-it, with a deck row, a question and an exercise on its
    first card."""
    card = session.exec(select(TheoryCard).where(TheoryCard.generation == generation).order_by(TheoryCard.step)).first()
    user = make_user(session)
    question = TheoryQuestion(theory_card_id=card.id, slug="q", type="mcq", kind="theory", prompt="?",
                              payload={"choices": ["a", "b"], "answer": 0}, llm_model="m")
    deck = UserTheoryCard(user_id=user.id, theory_card_id=card.id, leitner_bin=2)
    lesson = Lesson(user_id=user.id, learning_language="it", kind="new", start_time=datetime.utcnow(),
                    end_time=datetime.utcnow())
    session.add_all([question, deck, lesson, UserCourse(user_id=user.id, native_language_code="en",
                                                        learning_language_code="it", generation=generation)])
    session.commit()
    session.add(Exercise(lesson_id=lesson.id, user_theory_card_id=deck.id, theory_question_id=question.id,
                         exercise_type="theory_mcq", result="success", start_time=datetime.utcnow(),
                         end_time=datetime.utcnow()))
    session.commit()
    return user.id


def _left(session):
    return tuple(len(session.exec(select(t)).all()) for t in (TheoryQuestion, UserTheoryCard, Exercise, UserCourse))


def test_a_new_catalog_replaces_one_of_the_same_model_nobody_is_on(monkeypatch):
    calls = []
    monkeypatch.setattr(job, "call_llm_json", _fake(calls))
    monkeypatch.setattr(job, "current_model", lambda kind: "model-x")
    monkeypatch.setattr("app.services.course_service.queue.current_model", lambda kind: "model-x")
    with Session(engine) as session:
        _pair(session)
        _old_catalog(session, {"A1": 92, "A2": 91, "B1": 95, "B2": 74, "C1": 58, "C2": 44}, model="model-x")
        card = session.exec(select(TheoryCard).order_by(TheoryCard.step)).first()
        session.add(TheoryQuestion(theory_card_id=card.id, slug="q", type="mcq", kind="theory", prompt="?",
                                   payload={"choices": ["a", "b"], "answer": 0}, llm_model="m"))
        session.commit()
    assert job.run_catalog_job(pairs=["en-it"]) == 0
    assert {r.generation for r in _rows()} == {2} and len(_rows()) == 600  # generation 1 is gone
    with Session(engine) as session:
        assert _left(session) == (0, 0, 0, 0)  # its question too


def test_a_new_catalog_by_the_same_model_keeps_the_one_a_learner_is_on(monkeypatch):
    monkeypatch.setattr(job, "call_llm_json", _fake([]))
    monkeypatch.setattr(job, "current_model", lambda kind: "model-x")
    monkeypatch.setattr("app.services.course_service.queue.current_model", lambda kind: "model-x")
    with Session(engine) as session:
        _pair(session)
        _old_catalog(session, {"A1": 92, "A2": 91, "B1": 95, "B2": 74, "C1": 58, "C2": 44}, model="model-x")
        _learner_on(session, 1)
    assert job.run_catalog_job(pairs=["en-it"]) == 0
    assert {r.generation for r in _rows()} == {1, 2}
    with Session(engine) as session:
        assert _left(session) == (1, 1, 1, 1)


def test_a_catalog_by_another_model_stays_for_its_learners(monkeypatch):
    calls = []
    monkeypatch.setattr(job, "call_llm_json", _fake(calls))
    monkeypatch.setattr(job, "current_model", lambda kind: "model-y")
    monkeypatch.setattr("app.services.course_service.queue.current_model", lambda kind: "model-y")
    with Session(engine) as session:
        _pair(session)
        _old_catalog(session, {"A1": 92, "A2": 91, "B1": 95, "B2": 74, "C1": 58, "C2": 44}, model="model-x")
        _learner_on(session, 1)
    assert job.run_catalog_job(pairs=["en-it"]) == 0
    assert {r.generation for r in _rows()} == {1, 2}
    with Session(engine) as session:
        assert _left(session) == (1, 1, 1, 1)


def test_one_card_too_many_is_made_again_too(monkeypatch):
    calls = []
    monkeypatch.setattr(job, "call_llm_json", _fake(calls))
    with Session(engine) as session:
        _pair(session)
        _old_catalog(session, {**dict.fromkeys(LEVEL_COUNTS, 100), "C2": 101})
    assert job.run_catalog_job(pairs=["en-it"]) == 0
    assert _per_level(_rows(generation=2)) == dict.fromkeys(LEVEL_COUNTS, 100)


def test_a_dry_run_makes_nothing(monkeypatch):
    calls = []
    monkeypatch.setattr(job, "call_llm_json", _fake(calls))
    with Session(engine) as session:
        _pair(session)
        _old_catalog(session, {"A1": 120, "A2": 80, "B1": 80, "B2": 68, "C1": 52, "C2": 40})
    assert job.run_catalog_job(pairs=["en-it"], dry_run=True) == 0
    assert calls == [] and {r.generation for r in _rows()} == {1}


def test_catalog_pairs_order(monkeypatch):
    monkeypatch.setattr(
        "app.services.course_service.pairs.user_counts_by_pair",
        lambda _s: {"nl-it": 5, "en-it": 1, "en-fr": 3},
    )
    with Session(engine) as session:
        for code, name in (("en", "English"), ("it", "Italian"), ("nl", "Dutch"), ("fr", "French")):
            ensure_lang(session, code, name)
        session.add(TheoryCard(native_language_code="en", learning_language_code="fr", generation=1, step=1,
                               name="a.b", cefr="A1", scope="s", example="e", catalog_llm_model="old"))
        session.commit()
        # en-fr's one card is no catalog of 100 per level: it is made again, after the pairs without one
        assert [p.stem for p in catalog_pairs(session)] == ["nl-it", "en-it", "en-fr"]
        monkeypatch.setattr("app.services.course_service.queue.current_model", lambda kind: "new")
        assert [p.stem for p in catalog_pairs(session, older=True)] == ["nl-it", "en-it", "en-fr"]
        assert [p.stem for p in catalog_pairs(session, natives=["en"])] == ["en-it", "en-fr"]
        # a pair whose catalog failed in the last week goes last; an older failure does not count
        session.add(CourseCatalogFailure(native_language_code="nl", learning_language_code="it",
                                         failed_at=datetime.utcnow() - timedelta(days=1)))
        session.add(CourseCatalogFailure(native_language_code="en", learning_language_code="it",
                                         failed_at=datetime.utcnow() - timedelta(days=8)))
        session.commit()
        assert [p.stem for p in catalog_pairs(session, older=True)] == ["en-it", "en-fr", "nl-it"]


def test_catalog_pairs_without_users_follow_and_never_with_an_ancient_native(monkeypatch):
    """Without users_only (an admin run), every other pair of enabled languages follows the user pairs,
    the most speakers of both languages together first; an ancient or
    fictional language is never the native one."""
    monkeypatch.setattr("app.services.course_service.pairs.user_counts_by_pair", lambda _s: {"nl-it": 5})
    monkeypatch.setattr("app.services.course_service.queue.user_counts_by_pair", lambda _s: {"nl-it": 5})
    langs = {"en": 1100, "it": 68, "nl": 25, "la": 0}
    monkeypatch.setattr(
        "app.services.course_service.queue.get_enabled_language_codes", lambda _s: frozenset(langs),
    )
    with Session(engine) as session:
        for code, n in langs.items():
            ensure_lang(session, code, code.upper())
            language = session.get(Language, code)
            language.speakers = n
            language.category = "ancient" if code == "la" else "living"
        session.commit()
        assert [p.stem for p in catalog_pairs(session)] == ["nl-it"]
        assert [p.stem for p in catalog_pairs(session, users_only=False)] == [
            "nl-it",  # the user pair
            "it-en", "en-it",  # the bigger language learnt first
            "nl-en", "en-nl",
            "it-nl",
            "en-la", "it-la", "nl-la",  # Latin learnt only, never native
        ]


def test_store_generation_keeps_repetition():
    from app.services.course_service.catalog_store import store_generation

    with Session(engine) as session:
        ensure_lang(session, "en")
        ensure_lang(session, "lt")
        store_generation(
            session, native="en", learning="lt", llm_model="m",
            entries=[("a.b.x", "d", "e", "A1", "drill"), ("a.b.y", "d", "e", "A1", None)],
        )
        session.commit()
        rows = session.exec(select(TheoryCard).order_by(TheoryCard.step)).all()
        assert [r.repetition for r in rows] == ["drill", None]


def test_a_stale_catalog_is_made_again_next_to_the_old_one(monkeypatch):
    """The admin's buttons (``stale_prompts``): the current model's catalog, not made with today's
    instructions, gets a new generation; its learners keep theirs. A fresh one is skipped."""
    from app.services.course_service.catalog_prompt import LEVEL_COUNTS
    from app.services.course_service.queue import catalog_is_stale, catalog_pairs

    monkeypatch.setattr(job, "call_llm_json", _fake([]))
    monkeypatch.setattr(job, "current_model", lambda kind: "model-x")
    monkeypatch.setattr("app.services.course_service.queue.current_model", lambda kind: "model-x")
    with Session(engine) as session:
        _pair(session)
        _old_catalog(session, dict(LEVEL_COUNTS), model="model-x")
        _learner_on(session, 1)
        among = [job.parse_pair_stem("en-it")]
        assert not catalog_pairs(session, among=among, older=True)
        assert [p.stem for p in catalog_pairs(session, among=among, older=True, stale_prompts=True)] == ["en-it"]
        assert catalog_is_stale(session, job.parse_pair_stem("en-it"))
    assert job.run_items_job(["en-it"], stale_prompts=True) == 0
    assert {r.generation for r in _rows()} == {1, 2}
    with Session(engine) as session:
        assert not catalog_is_stale(session, job.parse_pair_stem("en-it"))
        assert not catalog_pairs(session, among=among, older=True, stale_prompts=True)
    assert job.run_items_job(["en-it"], stale_prompts=True) == 0  # fresh now: skipped
    assert {r.generation for r in _rows()} == {1, 2}


def test_prompt_refresh_keeps_the_old_catalog_and_progress(monkeypatch):
    from app.llm_config.versions import prompt_status
    from app.services.course_service.queue import catalog_pairs

    monkeypatch.setattr(job, "call_llm_json", _fake([]))
    monkeypatch.setattr(job, "current_model", lambda kind: "model-x")
    with Session(engine) as session:
        _pair(session)
        _old_catalog(session, {"A1": 2}, model="model-x")
        _learner_on(session, 1)
        assert catalog_pairs(session, users_only=False, prompt_filter="untracked")
        assert not catalog_pairs(session, users_only=False, prompt_filter="outdated")
    assert job.run_items_job(["en-it"], rerun=True) == 0
    assert {r.generation for r in _rows()} == {1, 2}
    assert all(prompt_status(r.catalog_prompt_version) == "current" for r in _rows(generation=2))
    with Session(engine) as session:
        assert _left(session) == (1, 1, 1, 1)
        assert not catalog_pairs(session, users_only=False, prompt_filter="untracked")
