"""Grammar catalog native–learning pair identity, list, import, and articles."""
from __future__ import annotations

from datetime import datetime, timedelta
from pathlib import Path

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
    GrammarPair,
    article_read_counts_by_pair,
    order_pairs_by_busyness,
    parse_grammar_pair_stem,
    rank_pairs_by_busyness,
)
from app.services.lemma_response_service import attach_grammar_tags
from app.services.user_grammar_service import GRAMMAR_ARTICLE_READ_SECONDS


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
                total_read_seconds=GRAMMAR_ARTICLE_READ_SECONDS,
            )
        )
        session.add(
            UserGrammar(
                user_id=int(user.id),
                grammar_catalog_id=int(en_cat.id),
                total_read_seconds=GRAMMAR_ARTICLE_READ_SECONDS - 1,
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


def test_fetch_features_orders_cefr_then_busiest_pair_then_step(client, monkeypatch):
    monkeypatch.setattr(
        "app.services.grammar_catalog_service.pair.user_counts_by_pair",
        lambda _session: {"nl-it": 5, "en-it": 1},
    )
    with Session(engine) as session:
        _ensure_lang(session, "it", "Italian")
        _ensure_lang(session, "nl", "Dutch")
        session.add_all(
            [
                GrammarCatalog(
                    native_language_code="en",
                    learning_language_code="it",
                    name="syntax.en.a1.low",
                    description="d",
                    example="e",
                    cefr="A1",
                    step=1,
                ),
                GrammarCatalog(
                    native_language_code="en",
                    learning_language_code="it",
                    name="syntax.en.a1.missing",
                    description="d",
                    example="e",
                    cefr="A1",
                    step=None,
                ),
                GrammarCatalog(
                    native_language_code="en",
                    learning_language_code="it",
                    name="syntax.en.a2",
                    description="d",
                    example="e",
                    cefr="A2",
                    step=1,
                ),
                GrammarCatalog(
                    native_language_code="nl",
                    learning_language_code="it",
                    name="syntax.nl.a1.high",
                    description="d",
                    example="e",
                    cefr="A1",
                    step=4,
                ),
                GrammarCatalog(
                    native_language_code="nl",
                    learning_language_code="it",
                    name="syntax.nl.a1.low",
                    description="d",
                    example="e",
                    cefr="A1",
                    step=2,
                ),
                GrammarCatalog(
                    native_language_code="nl",
                    learning_language_code="it",
                    name="syntax.nl.a2",
                    description="d",
                    example="e",
                    cefr="A2",
                    step=1,
                ),
            ]
        )
        session.commit()

        features = grammar_articles._fetch_features(
            session,
            pairs=rank_pairs_by_busyness(
                session,
                [
                    GrammarPair(native="en", learning="it"),
                    GrammarPair(native="nl", learning="it"),
                ],
            ),
            model=DEFAULT_GRAMMAR_GENERATION_MODEL,
        )

    assert [f["name"] for f in features] == [
        "syntax.nl.a1.low",
        "syntax.nl.a1.high",
        "syntax.en.a1.low",
        "syntax.en.a1.missing",
        "syntax.nl.a2",
        "syntax.en.a2",
    ]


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
    assert lines == [
        "A1: nl-it (1), en-it (1)",
        "A2: nl-it (1)",
    ]
    assert grammar_articles._queue_combo_lines(rows[:2]) == ["A1: nl-it (1), en-it (1)"]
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
    assert "A1: en-it (1)" in out
    assert "OK [1/1] en-it A1 step=1 syntax.job.test" in out

    with Session(engine) as session:
        catalog = session.get(GrammarCatalog, catalog_id)
        assert catalog is not None
        assert catalog.title == "Job title"
        assert catalog.text == "Article body"
        assert catalog.article_description == "Short EN"
        assert catalog.article_model == "test-model"
        assert catalog.quiz_weight is None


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
