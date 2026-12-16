"""The course catalog: its prompt, the check of an answer, the job and its queue."""
from datetime import datetime, timedelta

import pytest
from factories import ensure_lang
from sqlmodel import Session, select

from app.core.database import engine
from app.crons.jobs import course_catalog as job
from app.models.models import CourseCatalogFailure, TheoryCard
from app.services.course_service.catalog_prompt import (
    LEVEL_COUNTS,
    build_course_catalog_prompt,
    features_from_llm_payload,
    level_entries,
)
from app.services.course_service.catalog_store import latest_generation
from app.services.course_service.queue import catalog_pairs


def _prompt(level="A1", count=80, earlier=()):
    return build_course_catalog_prompt(
        native_name="English", learning_name="Italian", level=level, count=count, earlier_names=list(earlier)
    )


def test_catalog_prompt_per_level():
    a1 = _prompt()
    for text in ("atomic", "260", "2–4 rows", "80 to 96", "introduction cards", "none: this is the first level"):
        assert text in a1
    b1 = _prompt("B1", earlier=["a.b", "c.d"])
    assert "a.b, c.d" in b1 and "introduction cards" not in b1
    assert "C2 is literary" in _prompt("C2", 40)
    for text in (a1, b1):
        for token in ("{level}", "{count}", "{most}", "{native_name}", "{learning_name}",
                      "{earlier_names}", "{level_rules}"):
            assert token not in text


def _feat(name, description="Una regola.", example="Io parlo.", cefr="B2"):
    return {"name": name, "description": description, "example": example, "cefr": cefr}


def test_level_entries():
    features = [_feat(f"syntax.topic.p{i}") for i in range(10)]
    features += [_feat("syntax.topic.p0"), _feat("Bad Name"), _feat("syntax.topic.empty", description=""),
                 _feat("syntax.topic.taken")]
    out = level_entries(features, level="A2", count=10, taken={"syntax.topic.taken"})
    assert [e[0] for e in out] == [f"syntax.topic.p{i}" for i in range(10)]
    assert {e[3] for e in out} == {"A2"}
    assert out[0] == ("syntax.topic.p0", "Una regola.", "Io parlo.", "A2")
    with pytest.raises(ValueError, match="got 7"):
        level_entries(features[:7], level="A2", count=10, taken=set())
    assert len(level_entries([_feat(f"syntax.t.p{i}") for i in range(12)], level="A2", count=10, taken=set())) == 12
    with pytest.raises(ValueError, match="got 13"):  # over count plus a fifth: asked again, never trimmed
        level_entries([_feat(f"syntax.t.p{i}") for i in range(13)], level="A2", count=10, taken=set())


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
    out = level_entries(
        [_feat("Morpho.Article.Definite Lo"), _feat("lexicon.numbers.1_to_10")],
        level="A1", count=2, taken=set(),
    )
    assert [e[0] for e in out] == ["morphology.article.definite_lo", "lexicon_semantics.numbers.1_to_10"]


def _level_of(prompt: str) -> str:
    return prompt.split("you plan its ")[1].split(" ")[0]


def _fake(calls, *, short=()):
    def fake(**kwargs):
        calls.append(kwargs)
        level = _level_of(kwargs["prompt"])
        n = LEVEL_COUNTS[level]
        if level in short:
            n = 3
        return {"features": [_feat(f"syntax.{level.lower()}.p{i}", description=f"d {level} {i}",
                                   cefr="A1") for i in range(n)]}, {}
    return fake


def _pair(session):
    ensure_lang(session, "en", "English")
    ensure_lang(session, "it", "Italian")
    session.commit()


def test_job_stores_a_generation(monkeypatch):
    calls = []
    monkeypatch.setattr(job, "call_llm_json", _fake(calls))
    monkeypatch.setattr(job, "current_model", lambda kind: "model-x")
    with Session(engine) as session:
        _pair(session)
    assert job.run_catalog_job(pairs=["en-it"]) == 0
    assert len(calls) == 6
    assert calls[0]["feature"] == "course_catalog" and calls[0]["slow"] is True
    assert "syntax.a1.p0" in calls[1]["prompt"]
    with Session(engine) as session:
        rows = session.exec(select(TheoryCard).order_by(TheoryCard.step)).all()
    assert len(rows) == 400 and {r.generation for r in rows} == {1}
    assert [r.step for r in rows] == list(range(1, 401))
    assert [r.cefr for r in rows[:80]] == ["A1"] * 80 and rows[80].cefr == "A2" and rows[-1].cefr == "C2"
    assert rows[0].scope == "d A1 0" and rows[0].catalog_llm_model == "model-x" and rows[0].content is None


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
    with Session(engine) as session:
        rows = session.exec(select(TheoryCard)).all()
        assert latest_generation(session, native="en", learning="it") == 2
    assert len(rows) == 800 and {r.generation for r in rows if r.catalog_llm_model == "model-x"} == {1}


def test_job_retries_a_level_once(monkeypatch):
    calls = []
    fake = _fake(calls, short=("B2",))
    monkeypatch.setattr(job, "call_llm_json", fake)
    with Session(engine) as session:
        _pair(session)
        ensure_lang(session, "nl", "Dutch")
        session.commit()
    assert job.run_catalog_job(pairs=["en-it", "nl-it"], max_pairs=0) == 1
    b2 = [c for c in calls if _level_of(c["prompt"]) == "B2"]
    assert len(b2) == 4  # two tries per pair
    assert b2[1]["prompt"].startswith(b2[0]["prompt"]) and "rejected" in b2[1]["prompt"][len(b2[0]["prompt"]):]
    with Session(engine) as session:
        assert session.exec(select(TheoryCard)).all() == []
        failures = session.exec(select(CourseCatalogFailure)).all()
        assert {(f.native_language_code, f.learning_language_code) for f in failures} == {("en", "it"), ("nl", "it")}
    assert len([c for c in calls if _level_of(c["prompt"]) == "A1"]) == 2  # the second pair was tried
    monkeypatch.setattr(job, "call_llm_json", _fake(calls))  # the next night the model behaves
    assert job.run_catalog_job(pairs=["en-it"]) == 0
    with Session(engine) as session:
        failures = session.exec(select(CourseCatalogFailure)).all()
        assert [(f.native_language_code, f.learning_language_code) for f in failures] == [("nl", "it")]


def test_job_over_the_maximum_twice_skips_the_pair(monkeypatch):
    calls = []

    def fake(**kwargs):
        calls.append(kwargs)
        level = _level_of(kwargs["prompt"])
        n = LEVEL_COUNTS[level] * 2 if level == "A2" else LEVEL_COUNTS[level]
        return {"features": [_feat(f"syntax.{level.lower()}.p{i}") for i in range(n)]}, {}

    monkeypatch.setattr(job, "call_llm_json", fake)
    with Session(engine) as session:
        _pair(session)
    assert job.run_catalog_job(pairs=["en-it"]) == 1
    assert len([c for c in calls if _level_of(c["prompt"]) == "A2"]) == 2
    with Session(engine) as session:
        assert session.exec(select(TheoryCard)).all() == []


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
        assert [p.stem for p in catalog_pairs(session)] == ["nl-it", "en-it"]
        monkeypatch.setattr("app.services.course_service.queue.current_model", lambda kind: "new")
        assert [p.stem for p in catalog_pairs(session, older=True)] == ["nl-it", "en-it", "en-fr"]
        assert [p.stem for p in catalog_pairs(session, natives=["en"])] == ["en-it"]
        # a pair whose catalog failed in the last week goes last; an older failure does not count
        session.add(CourseCatalogFailure(native_language_code="nl", learning_language_code="it",
                                         failed_at=datetime.utcnow() - timedelta(days=1)))
        session.add(CourseCatalogFailure(native_language_code="en", learning_language_code="it",
                                         failed_at=datetime.utcnow() - timedelta(days=8)))
        session.commit()
        assert [p.stem for p in catalog_pairs(session, older=True)] == ["en-it", "en-fr", "nl-it"]
