"""Grammar catalog native–learning pair identity, list, import, and articles."""
from __future__ import annotations

from datetime import datetime, timedelta
from pathlib import Path
import uuid

import pytest
from sqlmodel import Session, select

from app.core.database import engine
from app.crons.jobs import grammar_articles, grammar_import
from app.models.grammar_catalog import DEFAULT_GRAMMAR_GENERATION_MODEL, GrammarCatalog
from app.models.grammar_catalog_lemma import GrammarCatalogLemma
from app.models.models import Concept, Language, Lemma, User, UserGrammar, UserGrammarReadEvent
from app.services.admin_analytics_service.grammar import get_grammar_lemma_dimensions
from app.services.grammar_catalog_service.catalog_upsert import upsert_catalog_for_pair
from app.services.grammar_catalog_service.helpers import feature_name_fallback_title
from app.services.grammar_catalog_service.pair import (
    ComboBusyness,
    GrammarPair,
    article_read_counts_by_pair,
    guide_queue_combo_lines,
    order_features_by_combo_busyness,
    order_pairs_by_busyness,
    parse_grammar_pair_stem,
    rank_guide_queue,
    rank_pairs_by_busyness,
)
from app.services.lemma_service.response import attach_grammar_tags


def test_feature_name_fallback_title_uses_leaf_segment():
    assert (
        feature_name_fallback_title("phonology.consonants.palatalization_basics")
        == "Palatalization Basics"
    )
    assert feature_name_fallback_title("morphology.articles") == "Articles"
    assert feature_name_fallback_title("") == ""


def _ensure_lang(session: Session, code: str, name: str) -> None:
    if session.get(Language, code) is None:
        session.add(Language(code=code, name=name))
        session.flush()


def _add_pair_user(session: Session, *, native: str, learning: str) -> User:
    suf = uuid.uuid4().hex[:8]
    user = User(
        username=f"guide_u_{suf}",
        email=f"guide_u_{suf}@test.local",
        password=User.hash_password("pw"),
        lang_native=native,
        lang_learning=learning,
    )
    session.add(user)
    session.flush()
    return user


def _feat(
    *,
    name: str,
    native: str,
    learning: str,
    cefr: str,
    step: int | None = 1,
    feat_id: int = 1,
) -> dict:
    return {
        "id": feat_id,
        "name": name,
        "native_language_code": native,
        "learning_language_code": learning,
        "cefr": cefr,
        "step": step,
    }


def test_order_pairs_by_busyness_user_counts_only():
    en_it = GrammarPair(native="en", learning="it")
    nl_it = GrammarPair(native="nl", learning="it")
    jp_it = GrammarPair(native="jp", learning="it")
    ordered = order_pairs_by_busyness(
        [en_it, nl_it, jp_it],
        user_counts={"nl-it": 5, "en-it": 1, "jp-it": 0},
    )
    assert [p.stem for p in ordered] == ["nl-it", "en-it", "jp-it"]


def test_order_pairs_by_busyness_reads_break_user_ties():
    en_it = GrammarPair(native="en", learning="it")
    nl_it = GrammarPair(native="nl", learning="it")
    fr_it = GrammarPair(native="fr", learning="it")
    ordered = order_pairs_by_busyness(
        [en_it, nl_it, fr_it],
        user_counts={"en-it": 2, "nl-it": 1, "fr-it": 1},
        read_counts={"en-it": 0, "nl-it": 4, "fr-it": 1},
    )
    assert [p.stem for p in ordered] == ["en-it", "nl-it", "fr-it"]


def test_article_read_counts_break_rank_when_users_tie(client, test_user):
    user, _headers = test_user
    with Session(engine) as session:
        db_user = session.get(User, user.id)
        assert db_user is not None
        db_user.lang_native = ""
        db_user.lang_learning = ""
        session.add(db_user)
        _ensure_lang(session, "it", "Italian")
        _ensure_lang(session, "nl", "Dutch")
        en_cat = GrammarCatalog(
            native_language_code="en",
            learning_language_code="it",
            name="syntax.en.read",
            description="d",
            example="e",
            cefr="A1",
            step=1,
            text="body",
        )
        nl_cat = GrammarCatalog(
            native_language_code="nl",
            learning_language_code="it",
            name="syntax.nl.read",
            description="d",
            example="e",
            cefr="A1",
            step=1,
            text="body",
        )
        session.add_all([en_cat, nl_cat])
        session.flush()
        session.add(
            UserGrammar(
                user_id=int(user.id),
                grammar_catalog_id=int(nl_cat.id),
                is_read=True,
            )
        )
        session.add(
            UserGrammar(
                user_id=int(user.id),
                grammar_catalog_id=int(en_cat.id),
                is_read=False,
                total_read_seconds=120,
            )
        )
        session.commit()
        counts = article_read_counts_by_pair(session)
        assert counts.get("nl-it") == 1
        assert counts.get("en-it", 0) == 0
        ranked = rank_pairs_by_busyness(
            session,
            [
                GrammarPair(native="en", learning="it"),
                GrammarPair(native="nl", learning="it"),
            ],
        )
        assert [p.stem for p in ranked] == ["nl-it", "en-it"]


def test_parse_grammar_pair_stem_accepts_native_learning():
    pair = parse_grammar_pair_stem("en-it")
    assert pair == GrammarPair(native="en", learning="it")
    assert pair.stem == "en-it"


@pytest.mark.parametrize("stem", ["it", "en_it", "en-it-nl", "e-it", "en-i", ""])
def test_parse_grammar_pair_stem_rejects_legacy_and_malformed(stem: str):
    with pytest.raises(ValueError):
        parse_grammar_pair_stem(stem)


def test_pair_from_path_rejects_single_language_filename():
    with pytest.raises(ValueError, match="native"):
        grammar_import._pair_from_path(Path("it.yaml"))


def test_upsert_catalog_for_pair_and_list_is_pair_scoped(client, test_user):
    _, headers = test_user
    with Session(engine) as session:
        _ensure_lang(session, "it", "Italian")
        _ensure_lang(session, "nl", "Dutch")
        session.commit()
        upsert_catalog_for_pair(
            session,
            GrammarPair(native="en", learning="it"),
            [(1, "morphology.articles.en", "English desc", "Ciao.", "A1")],
        )
        upsert_catalog_for_pair(
            session,
            GrammarPair(native="nl", learning="it"),
            [(1, "morphology.articles.nl", "Dutch desc", "Ciao.", "A1")],
        )
        en_cat = session.exec(
            select(GrammarCatalog).where(
                GrammarCatalog.native_language_code == "en",
                GrammarCatalog.learning_language_code == "it",
                GrammarCatalog.name == "morphology.articles.en",
            )
        ).one()
        en_cat.title = "Articles"
        en_cat.article_description = "LLM article blurb"
        en_cat.text = "body"
        session.add(en_cat)
        session.commit()

    en_it = client.get(
        "/api/v1/grammar-catalog",
        params={"learning_language_code": "it", "native_language_code": "en"},
        headers=headers,
    )
    nl_it = client.get(
        "/api/v1/grammar-catalog",
        params={"learning_language_code": "it", "native_language_code": "nl"},
        headers=headers,
    )
    assert en_it.status_code == 200
    assert nl_it.status_code == 200
    en_names = {f["name"] for f in en_it.json()["features"]}
    nl_names = {f["name"] for f in nl_it.json()["features"]}
    assert en_names == {"morphology.articles.en"}
    assert nl_names == {"morphology.articles.nl"}
    en_row = next(f for f in en_it.json()["features"] if f["name"] == "morphology.articles.en")
    nl_row = next(f for f in nl_it.json()["features"] if f["name"] == "morphology.articles.nl")
    assert en_row["article_description"] == "LLM article blurb"
    assert en_row["article_title"] == "Articles"
    assert nl_row["article_description"] == "Dutch desc"

    with Session(engine) as session:
        langs, _cefr, _cats = get_grammar_lemma_dimensions(session)
    pair_keys = {row[0] for row in langs}
    assert "en-it" in pair_keys
    assert "nl-it" in pair_keys
    display_by_key = {row[0]: row[1] for row in langs}
    assert "→" in display_by_key["en-it"]


def test_dictionary_badges_skip_tags_for_other_native(client, test_user):
    user, headers = test_user
    with Session(engine) as session:
        _ensure_lang(session, "it", "Italian")
        _ensure_lang(session, "nl", "Dutch")
        concept = Concept(user_id=user.id, term="ciao")
        session.add(concept)
        session.flush()
        lemma = Lemma(concept_id=concept.id, language_code="it")
        session.add(lemma)
        session.flush()

        en_cat = GrammarCatalog(
            native_language_code="en",
            learning_language_code="it",
            name="morphology.articles.en",
            description="d",
            example="e",
            cefr="A1",
            step=1,
            title="English articles",
            article_description="d",
            text="body",
        )
        nl_cat = GrammarCatalog(
            native_language_code="nl",
            learning_language_code="it",
            name="morphology.articles.nl",
            description="d",
            example="e",
            cefr="A1",
            step=1,
            title="Nederlandse lidwoorden",
            article_description="d",
            text="body",
        )
        session.add(en_cat)
        session.add(nl_cat)
        session.flush()
        session.add(
            GrammarCatalogLemma(
                grammar_catalog_id=int(en_cat.id),
                lemma_id=int(lemma.id),
                confidence_score=0.9,
                is_primary=True,
                native_language_code="en",
                learning_language_code="it",
            )
        )
        session.add(
            GrammarCatalogLemma(
                grammar_catalog_id=int(nl_cat.id),
                lemma_id=int(lemma.id),
                confidence_score=0.8,
                is_primary=True,
                native_language_code="nl",
                learning_language_code="it",
            )
        )
        session.commit()
        session.refresh(lemma)

        en_tags = attach_grammar_tags(session, [lemma], "en")[0].grammar_tags
        nl_tags = attach_grammar_tags(session, [lemma], "nl")[0].grammar_tags

    assert [t.title for t in en_tags] == ["English articles"]
    assert [t.title for t in nl_tags] == ["Nederlandse lidwoorden"]


def test_order_features_by_combo_busyness_users_then_reads():
    busyness = {
        ("en-lt", "A1"): ComboBusyness(users=2, reads=20),
        ("en-am", "A1"): ComboBusyness(users=2, reads=19),
        ("en-lt", "A2"): ComboBusyness(users=2, reads=18),
        ("en-lt", "B1"): ComboBusyness(users=1, reads=20),
    }
    rows = [
        _feat(name="lt.b1", native="en", learning="lt", cefr="B1", feat_id=4),
        _feat(name="lt.a2", native="en", learning="lt", cefr="A2", feat_id=3),
        _feat(name="am.a1", native="en", learning="am", cefr="A1", feat_id=2),
        _feat(name="lt.a1", native="en", learning="lt", cefr="A1", feat_id=1),
    ]
    ordered = order_features_by_combo_busyness(rows, busyness)
    assert [f["name"] for f in ordered] == ["lt.a1", "am.a1", "lt.a2", "lt.b1"]
    lines = guide_queue_combo_lines(ordered, busyness)
    assert lines == [
        "en-lt A1: 2 users, 20 reads (1)",
        "en-am A1: 2 users, 19 reads (1)",
        "en-lt A2: 2 users, 18 reads (1)",
        "en-lt B1: 1 user, 20 reads (1)",
    ]


def test_order_features_by_combo_busyness_cefr_before_pair_when_users_and_reads_tie():
    busyness = {
        ("en-aa", "A2"): ComboBusyness(users=2, reads=10),
        ("en-zz", "A1"): ComboBusyness(users=2, reads=10),
    }
    rows = [
        _feat(name="aa.a2", native="en", learning="aa", cefr="A2", feat_id=1),
        _feat(name="zz.a1", native="en", learning="zz", cefr="A1", feat_id=2),
    ]
    ordered = order_features_by_combo_busyness(rows, busyness)
    assert [f["name"] for f in ordered] == ["zz.a1", "aa.a2"]


def test_rank_guide_queue_skips_empty_combos_and_keeps_a1_with_users_only(
    client,
):
    with Session(engine) as session:
        _ensure_lang(session, "zx", "Test ZX")
        _ensure_lang(session, "zy", "Test ZY")
        _ensure_lang(session, "zz", "Test ZZ")
        session.add_all(
            [
                GrammarCatalog(
                    native_language_code="zx",
                    learning_language_code="zy",
                    name="syntax.lt.a1.low",
                    description="d",
                    example="e",
                    cefr="A1",
                    step=1,
                ),
                GrammarCatalog(
                    native_language_code="zx",
                    learning_language_code="zy",
                    name="syntax.lt.a1.high",
                    description="d",
                    example="e",
                    cefr="A1",
                    step=2,
                ),
                GrammarCatalog(
                    native_language_code="zx",
                    learning_language_code="zy",
                    name="syntax.lt.a2",
                    description="d",
                    example="e",
                    cefr="A2",
                    step=1,
                ),
                GrammarCatalog(
                    native_language_code="zx",
                    learning_language_code="zz",
                    name="syntax.am.a1",
                    description="d",
                    example="e",
                    cefr="A1",
                    step=1,
                ),
                GrammarCatalog(
                    native_language_code="zx",
                    learning_language_code="zz",
                    name="syntax.am.a2",
                    description="d",
                    example="e",
                    cefr="A2",
                    step=1,
                ),
            ]
        )
        session.flush()
        _add_pair_user(session, native="zx", learning="zy")
        _add_pair_user(session, native="zx", learning="zy")
        session.commit()
        features = grammar_articles._fetch_features(
            session,
            pairs=[
                GrammarPair(native="zx", learning="zy"),
                GrammarPair(native="zx", learning="zz"),
            ],
            model=DEFAULT_GRAMMAR_GENERATION_MODEL,
        )
        ranked, busyness, skipped = rank_guide_queue(session, features)

    assert skipped == 3
    assert [f["name"] for f in ranked] == ["syntax.lt.a1.low", "syntax.lt.a1.high"]
    assert busyness[("zx-zy", "A1")].users == 2
    assert busyness[("zx-zy", "A1")].reads == 0
    assert busyness[("zx-zz", "A1")].users == 0
    assert busyness[("zx-zy", "A2")].has_demand is False


def test_combo_busyness_counts_later_level_users_on_earlier_bands(client):
    with Session(engine) as session:
        _ensure_lang(session, "zw", "Test ZW")
        _ensure_lang(session, "zy", "Test ZY")
        a1 = GrammarCatalog(
            native_language_code="zw",
            learning_language_code="zy",
            name="syntax.lt.a1",
            description="d",
            example="e",
            cefr="A1",
            step=1,
            text="body",
        )
        a2 = GrammarCatalog(
            native_language_code="zw",
            learning_language_code="zy",
            name="syntax.lt.a2",
            description="d",
            example="e",
            cefr="A2",
            step=1,
        )
        session.add_all([a1, a2])
        session.flush()
        still_a1 = _add_pair_user(session, native="zw", learning="zy")
        at_a2 = _add_pair_user(session, native="zw", learning="zy")
        session.add(
            UserGrammar(
                user_id=int(at_a2.id),
                grammar_catalog_id=int(a1.id),
                is_read=True,
            )
        )
        session.add(
            UserGrammar(
                user_id=int(still_a1.id),
                grammar_catalog_id=int(a1.id),
                is_read=False,
            )
        )
        session.commit()
        features = grammar_articles._fetch_features(
            session,
            pairs=[GrammarPair(native="zw", learning="zy")],
            model=DEFAULT_GRAMMAR_GENERATION_MODEL,
        )
        ranked, busyness, skipped = rank_guide_queue(session, features)

    assert skipped == 0
    assert busyness[("zw-zy", "A1")].users == 2
    assert busyness[("zw-zy", "A1")].reads == 1
    assert busyness[("zw-zy", "A2")].users == 1
    assert busyness[("zw-zy", "A2")].reads == 0
    assert [f["name"] for f in ranked] == ["syntax.lt.a1", "syntax.lt.a2"]


def test_article_queue_summary_counts_levels_and_pairs():
    rows = [
        {
            "cefr": "A1",
            "native_language_code": "nl",
            "learning_language_code": "it",
        },
        {
            "cefr": "a1",
            "native_language_code": "en",
            "learning_language_code": "it",
        },
        {
            "cefr": "A2",
            "native_language_code": "nl",
            "learning_language_code": "it",
        },
    ]
    lines = grammar_articles._queue_combo_lines(rows)
    assert lines == ["nl-it A1 (1)", "en-it A1 (1)", "nl-it A2 (1)"]
    assert grammar_articles._queue_combo_lines(rows[:2]) == [
        "nl-it A1 (1)",
        "en-it A1 (1)",
    ]
    assert grammar_articles._planned_count(10, None, None) == 10
    assert grammar_articles._planned_count(10, 3, 8) == 3
    assert grammar_articles._planned_count(10, None, 4) == 4
    assert grammar_articles.normalize_max_per_run(None) == 50
    assert grammar_articles.normalize_max_per_run(50) == 50
    assert grammar_articles.normalize_max_per_run(0) is None


def test_grammar_articles_job_uses_catalog_pair_not_users(client, monkeypatch, capsys):
    client.get("/health")
    with Session(engine) as session:
        _ensure_lang(session, "it", "Italian")
        session.commit()
        catalog = GrammarCatalog(
            native_language_code="en",
            learning_language_code="it",
            name="syntax.job.test",
            description="Feature blurb",
            example="Ciao.",
            cefr="A1",
            step=1,
            model="test-model",
        )
        session.add(catalog)
        _add_pair_user(session, native="en", learning="it")
        session.commit()
        catalog_id = int(catalog.id)

    monkeypatch.setattr(
        grammar_articles,
        "call_gemini_api",
        lambda **_kwargs: (
            {
                "description": "Short EN",
                "text": "Article body",
                "feature_title": "Job title",
            },
            {"total_tokens": 3, "cost_usd": 0.0},
        ),
    )
    monkeypatch.setattr(
        grammar_articles,
        "get_gemini_grammar_article_temperature",
        lambda: 0.0,
    )

    with Session(engine) as session:
        grammar_articles.run(
            session,
            overwrite=False,
            pairs=["en-it"],
            native=None,
            learning=None,
            model_name="test-model",
        )

    out = capsys.readouterr().out
    assert "SKIP" not in out
    assert "Candidates: 1 missing articles; will generate 1" in out
    assert any(
        line.startswith("en-it A1:") and line.endswith("(1)")
        for line in out.splitlines()
    )
    assert "OK [1/1] en-it A1 step=1 syntax.job.test" in out

    with Session(engine) as session:
        catalog = session.get(GrammarCatalog, catalog_id)
        assert catalog is not None
        assert catalog.title == "Job title"
        assert catalog.text == "Article body"
        assert catalog.article_description == "Short EN"
        assert catalog.article_model == "test-model"
        assert catalog.quiz_weight is None


def test_grammar_articles_job_skips_combos_without_users_or_reads(
    client, monkeypatch, capsys
):
    client.get("/health")
    with Session(engine) as session:
        _ensure_lang(session, "zq", "Test ZQ")
        _ensure_lang(session, "zr", "Test ZR")
        catalog = GrammarCatalog(
            native_language_code="zq",
            learning_language_code="zr",
            name="syntax.empty.a2",
            description="Feature blurb",
            example="Ciao.",
            cefr="A2",
            step=1,
            model="test-model",
        )
        session.add(catalog)
        session.commit()

    monkeypatch.setattr(
        grammar_articles,
        "call_gemini_api",
        lambda **_kwargs: (_ for _ in ()).throw(AssertionError("Gemini should not run")),
    )

    with Session(engine) as session:
        grammar_articles.run(
            session,
            overwrite=False,
            pairs=["zq-zr"],
            native=None,
            learning=None,
            model_name="test-model",
        )

    out = capsys.readouterr().out
    assert "No pair+level combos with users or article reads" in out
    assert "OK" not in out


def test_overwrite_deletes_articles_tags_and_user_progress(client, test_user):
    user, _headers = test_user
    with Session(engine) as session:
        _ensure_lang(session, "it", "Italian")
        concept = Concept(user_id=user.id, term="ciao")
        session.add(concept)
        session.flush()
        lemma = Lemma(concept_id=concept.id, language_code="it")
        session.add(lemma)
        session.flush()
        catalog = GrammarCatalog(
            native_language_code="en",
            learning_language_code="it",
            name="morphology.articles.old",
            description="old desc",
            example="Ciao.",
            cefr="A1",
            step=1,
            title="Old article",
            article_description="old blurb",
            text="old body",
        )
        session.add(catalog)
        session.flush()
        catalog_id = int(catalog.id)
        lemma_id = int(lemma.id)
        now = datetime.utcnow()
        session.add(
            GrammarCatalogLemma(
                grammar_catalog_id=catalog_id,
                lemma_id=lemma_id,
                confidence_score=0.9,
                is_primary=True,
                native_language_code="en",
                learning_language_code="it",
            )
        )
        session.add(
            UserGrammar(
                user_id=int(user.id),
                grammar_catalog_id=catalog_id,
                is_favorite=True,
                total_read_seconds=30,
            )
        )
        session.add(
            UserGrammarReadEvent(
                user_id=int(user.id),
                grammar_catalog_id=catalog_id,
                learning_language="it",
                started_at=now - timedelta(seconds=30),
                ended_at=now,
                duration_seconds=30,
            )
        )
        session.commit()

        status, inserted = upsert_catalog_for_pair(
            session,
            GrammarPair(native="en", learning="it"),
            [(1, "morphology.articles.new", "new desc", "Ciao.", "A1")],
            overwrite=True,
        )

        assert status == "imported"
        assert inserted == 1
        leftover_old = session.exec(
            select(GrammarCatalog).where(
                GrammarCatalog.name == "morphology.articles.old"
            )
        ).first()
        assert leftover_old is None
        assert (
            session.exec(
                select(GrammarCatalogLemma).where(
                    GrammarCatalogLemma.lemma_id == lemma_id
                )
            ).first()
            is None
        )
        assert (
            session.exec(
                select(UserGrammar).where(UserGrammar.user_id == int(user.id))
            ).first()
            is None
        )
        assert (
            session.exec(
                select(UserGrammarReadEvent).where(
                    UserGrammarReadEvent.user_id == int(user.id)
                )
            ).first()
            is None
        )
        replacement = session.exec(
            select(GrammarCatalog).where(
                GrammarCatalog.native_language_code == "en",
                GrammarCatalog.learning_language_code == "it",
            )
        ).one()
        assert replacement.name == "morphology.articles.new"
        assert replacement.title is None
        assert replacement.text is None
