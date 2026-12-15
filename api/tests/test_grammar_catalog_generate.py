"""Tests for grammar catalog generation (YAML + DB) and prompt/validation."""
from __future__ import annotations

from pathlib import Path

import pytest
import yaml
from factories import ensure_lang
from sqlmodel import Session, select

from app.core.database import engine
from app.crons.jobs import grammar_catalog as grammar_catalog_job
from app.models.grammar_catalog import GrammarCatalog
from app.models.models import User
from app.services.grammar_catalog_service.generate_prompt import (
    build_catalog_generation_prompt,
    build_catalog_repair_prompt,
)
from app.services.grammar_catalog_service.pair import GrammarPair
from app.services.grammar_catalog_service.yaml_io import (
    _sort_features,
    catalog_entries_from_features,
    dump_catalog_entries,
    features_from_llm_payload,
    parse_catalog_mapping,
)


def _feature(name: str, cefr: str = "A1", description: str = "Korte uitleg.") -> dict[str, str]:
    return {
        "name": name,
        "description": description,
        "example": "Ciao.",
        "cefr": cefr,
    }


def _spread_features(n: int = 100) -> list[dict[str, str]]:
    cats = [
        "introduction",
        "phonology",
        "orthography",
        "morphology",
        "syntax",
        "lexicon_semantics",
        "pragmatics",
        "discourse",
    ]
    levels = ["A1", "A2", "B1", "B2", "C1", "C2"]
    out: list[dict[str, str]] = []
    i = 0
    while len(out) < n:
        cat = cats[i % len(cats)]
        cefr = levels[i % len(levels)]
        out.append(_feature(f"{cat}.topic.item_{i}", cefr))
        i += 1
    return out


def test_resolve_generate_pairs_explicit_and_user_pairs(client, test_user):
    user, _headers = test_user
    with Session(engine) as session:
        ensure_lang(session, "it", "Italian")
        ensure_lang(session, "nl", "Dutch")
        db_user = session.get(User, user.id)
        assert db_user is not None
        db_user.lang_native = "en"
        db_user.lang_learning = "it"
        session.add(db_user)
        session.commit()
        assert grammar_catalog_job.resolve_generate_pairs(
            session, pairs=None, native="nl", learning="it"
        ) == [GrammarPair(native="nl", learning="it")]
        assert grammar_catalog_job.resolve_generate_pairs(
            session, pairs=["nl-it"], native=None, learning=None
        ) == [GrammarPair(native="nl", learning="it")]
        user_pairs = grammar_catalog_job.resolve_generate_pairs(
            session, pairs=None, native=None, learning=None
        )
        assert GrammarPair(native="en", learning="it") in user_pairs


def test_catalog_resolve_orders_busiest_pair_first(client, monkeypatch):
    monkeypatch.setattr(
        "app.services.grammar_catalog_service.pair.user_counts_by_pair",
        lambda _session: {"nl-it": 5, "en-it": 1},
    )
    with Session(engine) as session:
        ensure_lang(session, "it", "Italian")
        ensure_lang(session, "nl", "Dutch")
        session.commit()
        resolved = grammar_catalog_job.resolve_generate_pairs(
            session, pairs=None, native=None, learning=None
        )
        stems = [p.stem for p in resolved]
        assert stems.index("nl-it") < stems.index("en-it")
        explicit = grammar_catalog_job.resolve_generate_pairs(
            session, pairs=["en-it", "nl-it"], native=None, learning=None
        )
        assert [p.stem for p in explicit] == ["nl-it", "en-it"]


def test_run_catalog_job_without_pairs_dry_run_ok(client, monkeypatch):
    monkeypatch.setattr(
        grammar_catalog_job,
        "call_llm_json",
        lambda **_kwargs: (_ for _ in ()).throw(AssertionError("LLM should not run")),
    )
    assert grammar_catalog_job.run_catalog_job(dry_run=True) == 0


def test_prompt_is_native_about_learning_and_matches_existing_shape():
    prompt = build_catalog_generation_prompt(
        native_name="Dutch",
        learning_name="Italian",
        native_code="nl",
        learning_code="it",
        count=100,
    )
    assert "Dutch" in prompt
    assert "Italian" in prompt
    assert "nl" in prompt
    assert "it" in prompt
    assert "100" in prompt
    assert "lexicon_semantics" in prompt
    assert "IN Dutch" in prompt
    assert "OF Italian" in prompt
    assert '"features"' in prompt
    assert "morphology.article.definite_forms" in prompt
    assert "not a generic T syllabus" in prompt
    assert "Japanese for English speakers" in prompt
    assert "Floor, not a budget" in prompt
    assert "accusative singular without accusative plural" in prompt
    assert "what kind of language T is" in prompt
    assert "what learning T from N is like" in prompt
    assert "gentle briefing" in prompt
    assert "singular before plural" in prompt
    assert "0–4 lessons max" not in prompt
    assert "Zero C2 is a reject" in prompt
    assert "every CEFR level A1, A2, B1, B2, C1, and C2 must appear" in prompt


def test_feature_name_may_start_later_segment_with_digit():
    entries = catalog_entries_from_features(
        [_feature("lexicon_semantics.numbers.1_to_10")],
        count=1,
    )
    assert entries[0][1] == "lexicon_semantics.numbers.1_to_10"


def test_catalog_entries_skips_one_invalid_name_if_count_still_ok():
    entries = catalog_entries_from_features(
        [
            _feature("morphology.article.definite_forms"),
            _feature("1_to_10.numbers.basic"),
        ],
        count=1,
    )
    assert [row[1] for row in entries] == ["morphology.article.definite_forms"]


def test_catalog_entries_from_features_roundtrip_yaml():
    entries = catalog_entries_from_features(
        [
            _feature("syntax.questions.wh_questions_basic"),
            _feature("morphology.article.definite_forms"),
        ],
        count=2,
    )
    dumped = dump_catalog_entries(entries)
    parsed = parse_catalog_mapping(yaml.safe_load(dumped), source="roundtrip")
    assert [row[1] for row in parsed] == [
        "morphology.article.definite_forms",
        "syntax.questions.wh_questions_basic",
    ]


def test_catalog_sorts_simpler_forms_first():
    entries = catalog_entries_from_features(
        [
            _feature("morphology.noun.dative_plural"),
            _feature("morphology.noun.dative_singular"),
            _feature("morphology.numeral.tens"),
            _feature("morphology.numeral.cardinal_1_10"),
            _feature("morphology.noun.nominative_plural"),
            _feature("morphology.noun.nominative_singular"),
            _feature("morphology.noun.accusative_singular"),
        ],
        count=7,
    )
    assert [row[1] for row in entries] == [
        "morphology.noun.nominative_singular",
        "morphology.noun.nominative_plural",
        "morphology.noun.accusative_singular",
        "morphology.noun.dative_singular",
        "morphology.noun.dative_plural",
        "morphology.numeral.cardinal_1_10",
        "morphology.numeral.tens",
    ]


def test_existing_en_it_yaml_still_parses():
    path = (
        Path(__file__).resolve().parents[1]
        / "assets"
        / "yaml"
        / "grammar_catalog"
        / "en-it.yaml"
    )
    raw = yaml.safe_load(path.read_text(encoding="utf-8"))
    rows = parse_catalog_mapping(raw, source=str(path))
    assert len(rows) > 50
    assert rows[0][4] == "A1"


def test_en_lt_yaml_is_in_pedagogical_order():
    path = (
        Path(__file__).resolve().parents[1]
        / "assets"
        / "yaml"
        / "grammar_catalog"
        / "en-lt.yaml"
    )
    raw = yaml.safe_load(path.read_text(encoding="utf-8"))
    rows = parse_catalog_mapping(raw, source=str(path))
    names = [row[1] for row in rows]
    ordered = _sort_features([(n, d, e, c) for _step, n, d, e, c in rows])
    assert names == [row[0] for row in ordered]
    index = {name: i for i, name in enumerate(names)}
    assert index["morphology.noun.nominative_singular"] < index["morphology.noun.nominative_plural"]
    assert index["morphology.noun.dative_singular"] < index["morphology.noun.dative_plural"]
    assert index["morphology.numeral.cardinal_1_10"] < index["morphology.numeral.tens"]


def test_spread_validation_requires_core_categories_and_levels():
    catalog_entries_from_features(_spread_features(100), count=100)
    missing_c2 = [f for f in _spread_features(100) if f["cefr"] != "C2"]
    with pytest.raises(ValueError, match="CEFR"):
        catalog_entries_from_features(missing_c2, count=100)


def test_catalog_entries_allows_more_than_count():
    entries = catalog_entries_from_features(_spread_features(150), count=100)
    assert len(entries) == 150


def test_catalog_entries_rejects_below_floor():
    with pytest.raises(ValueError, match="at least"):
        catalog_entries_from_features(_spread_features(50), count=100)


def test_spread_requires_a1_introduction_opening():
    features = [
        f
        for f in _spread_features(100)
        if not f["name"].startswith("introduction.")
    ]
    while len(features) < 100:
        i = len(features)
        features.append(_feature(f"morphology.topic.pad_{i}", "A1"))
    with pytest.raises(ValueError, match="introduction"):
        catalog_entries_from_features(features, count=100)


def test_features_from_llm_accepts_mapping_or_list():
    listed = features_from_llm_payload(
        {"features": [_feature("morphology.nouns.gender")]}
    )
    mapped = features_from_llm_payload(
        {"morphology.nouns.gender": {"description": "Uitleg.", "example": "Ciao.", "cefr": "A1"}}
    )
    assert listed[0]["name"] == "morphology.nouns.gender"
    assert mapped[0]["name"] == "morphology.nouns.gender"


def test_generate_job_writes_yaml_and_upserts(tmp_path, monkeypatch):
    calls: list[dict] = []

    def _fake_llm(**kwargs):
        calls.append(kwargs)
        return (
            {"features": [_feature("morphology.article.definite_forms", description="Nederlandse uitleg.")]},
            {"total_tokens": 9, "cost_usd": 0.0, "model_name": "gpt-writer"},
        )

    monkeypatch.setattr(grammar_catalog_job, "call_llm_json", _fake_llm)

    with Session(engine) as session:
        ensure_lang(session, "it", "Italian")
        ensure_lang(session, "nl", "Dutch")
        session.commit()
        grammar_catalog_job.run(
            session,
            pairs=["nl-it"],
            native=None,
            learning=None,
            overwrite=False,
            dry_run=False,
            count=1,
            model_name="test-model",
            yaml_dir=tmp_path,
        )

    yaml_file = tmp_path / "nl-it.yaml"
    assert yaml_file.is_file()
    payload = yaml.safe_load(yaml_file.read_text(encoding="utf-8"))
    assert "morphology.article.definite_forms" in payload
    assert payload["morphology.article.definite_forms"]["description"] == "Nederlandse uitleg."
    assert calls and calls[0]["feature"] == "grammar_catalog"
    assert calls[0]["slow"] is True  # a catalog may take the model up to 10 minutes

    with Session(engine) as session:
        rows = session.exec(
            select(GrammarCatalog).where(
                GrammarCatalog.native_language_code == "nl",
                GrammarCatalog.learning_language_code == "it",
            )
        ).all()
    assert len(rows) == 1
    assert rows[0].description == "Nederlandse uitleg."
    assert (rows[0].model, rows[0].llm_model) == ("test-model", "gpt-writer")  # label, and the LLM


def test_generate_job_skips_when_current_model_rows_exist(tmp_path, monkeypatch):
    def _boom(**_kwargs):
        raise AssertionError("LLM should not be called")

    monkeypatch.setattr(grammar_catalog_job, "call_llm_json", _boom)

    with Session(engine) as session:
        ensure_lang(session, "it", "Italian")
        ensure_lang(session, "nl", "Dutch")
        session.add(
            GrammarCatalog(
                native_language_code="nl",
                learning_language_code="it",
                name="morphology.article.definite_forms",
                description="existing",
                example="Ciao.",
                cefr="A1",
                step=1,
                model="test-model",
            )
        )
        session.commit()
        grammar_catalog_job.run(
            session,
            pairs=["nl-it"],
            native=None,
            learning=None,
            overwrite=False,
            dry_run=False,
            count=1,
            model_name="test-model",
            yaml_dir=tmp_path,
        )

    with Session(engine) as session:
        rows = session.exec(
            select(GrammarCatalog).where(
                GrammarCatalog.native_language_code == "nl",
                GrammarCatalog.learning_language_code == "it",
                GrammarCatalog.model == "test-model",
            )
        ).all()
    assert len(rows) == 1
    assert rows[0].description == "existing"


def test_generate_job_returns_failure_when_pair_raises(tmp_path, monkeypatch, capsys):
    monkeypatch.setattr(
        grammar_catalog_job,
        "call_llm_json",
        lambda **_kwargs: (_ for _ in ()).throw(RuntimeError("llm down")),
    )
    summaries: list[str | None] = []
    monkeypatch.setattr(
        grammar_catalog_job,
        "set_run_summary",
        lambda *parts: summaries.append("\n".join(p for p in parts if p)),
    )

    with Session(engine) as session:
        ensure_lang(session, "it", "Italian")
        ensure_lang(session, "nl", "Dutch")
        session.commit()
        code = grammar_catalog_job.run(
            session,
            pairs=["nl-it"],
            native=None,
            learning=None,
            overwrite=False,
            dry_run=False,
            count=1,
            model_name="test-model",
            yaml_dir=tmp_path,
        )

    out = capsys.readouterr().out
    assert code == 1
    assert "ERROR nl-it: llm down" in out
    assert summaries
    assert "failed=1" in summaries[-1]
    assert "ERROR nl-it: llm down" in summaries[-1]


def test_repair_prompt_asks_for_missing_c2():
    prompt = build_catalog_repair_prompt(
        native_name="English",
        learning_name="Filipino",
        native_code="en",
        learning_code="tl",
        error="en-tl: missing CEFR levels ['C2']",
        existing_names=["introduction.language.family"],
        count=100,
    )
    assert "missing CEFR levels ['C2']" in prompt
    assert "English" in prompt
    assert "Filipino" in prompt
    assert "introduction.language.family" in prompt
    assert "at least 8 new lessons per missing level" in prompt


def test_generate_job_repairs_missing_c2(tmp_path, monkeypatch, capsys):
    calls: list[str] = []

    def _fake_llm(*, prompt: str, **_kwargs):
        calls.append(prompt)
        if "rejected" in prompt:
            extra = [f for f in _spread_features(100) if f["cefr"] == "C2"]
            return ({"features": extra}, {"total_tokens": 4, "cost_usd": 0.0})
        missing_c2 = [f for f in _spread_features(100) if f["cefr"] != "C2"]
        return ({"features": missing_c2}, {"total_tokens": 9, "cost_usd": 0.0})

    monkeypatch.setattr(grammar_catalog_job, "call_llm_json", _fake_llm)

    with Session(engine) as session:
        ensure_lang(session, "it", "Italian")
        ensure_lang(session, "nl", "Dutch")
        session.commit()
        code = grammar_catalog_job.run(
            session,
            pairs=["nl-it"],
            native=None,
            learning=None,
            overwrite=False,
            dry_run=False,
            count=100,
            model_name="test-model",
            yaml_dir=tmp_path,
        )

    out = capsys.readouterr().out
    assert code == 0
    assert "catalog rejected" in out
    assert "missing CEFR levels" in out
    assert "requesting repair lessons" in out
    assert len(calls) == 2
    assert "rejected" in calls[1]
    yaml_file = tmp_path / "nl-it.yaml"
    assert yaml_file.is_file()
    payload = yaml.safe_load(yaml_file.read_text(encoding="utf-8"))
    assert any(row.get("cefr") == "C2" for row in payload.values())


def test_generate_job_respects_max_pairs(tmp_path, monkeypatch, capsys):
    calls: list[dict] = []

    def _fake_llm(**kwargs):
        calls.append(kwargs)
        return (
            {"features": [_feature("morphology.article.definite_forms")]},
            {"total_tokens": 1, "cost_usd": 0.0},
        )

    monkeypatch.setattr(grammar_catalog_job, "call_llm_json", _fake_llm)
    monkeypatch.setattr(
        "app.services.grammar_catalog_service.pair.user_counts_by_pair",
        lambda _session: {"nl-it": 5, "en-it": 1},
    )

    with Session(engine) as session:
        ensure_lang(session, "en", "English")
        ensure_lang(session, "it", "Italian")
        ensure_lang(session, "nl", "Dutch")
        session.commit()
        grammar_catalog_job.run(
            session,
            pairs=["en-it", "nl-it"],
            native=None,
            learning=None,
            overwrite=False,
            dry_run=False,
            count=1,
            model_name="test-model",
            yaml_dir=tmp_path,
            max_pairs=1,
        )

    out = capsys.readouterr().out
    assert "Candidates: 2 catalogs to make (missing); will generate 1" in out
    assert "Pairs: nl-it" in out
    assert (tmp_path / "nl-it.yaml").is_file()
    assert not (tmp_path / "en-it.yaml").is_file()
    assert len(calls) == 1


def test_slow_calls_use_the_long_timeout_client(monkeypatch):
    """A catalog (slow=True) goes to the client that waits 10 minutes; others to the default one."""
    from app.core import llm as core_llm
    from app.services import llm_service

    used = []

    class _Fake:
        def __init__(self, name):
            self.name = name

        def json(self, *_args, **_kwargs):
            used.append(self.name)

            class _R:
                value = {}
                usage = None

            return _R()

    monkeypatch.setattr(llm_service, "get_llm", lambda: _Fake("default"))
    monkeypatch.setattr(llm_service, "get_slow_llm", lambda: _Fake("slow"))
    monkeypatch.setattr(llm_service, "usage_dict", lambda _u: {})
    llm_service.call_llm_json("p", feature="grammar_catalog", slow=True)
    llm_service.call_llm_json("p", feature="grammar_article")
    assert used == ["slow", "default"]
    assert core_llm.SLOW_TIMEOUT_S == 600
