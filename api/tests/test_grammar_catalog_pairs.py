"""Grammar catalog native–learning pair identity, list, import, and articles."""
from __future__ import annotations

from pathlib import Path

import pytest
from sqlmodel import Session, select

from app.core.database import engine
from app.crons.jobs import grammar_articles, grammar_import
from app.models.grammar_article import GrammarArticle
from app.models.grammar_catalog import GrammarCatalog
from app.models.grammar_catalog_lemma import GrammarCatalogLemma
from app.models.models import Concept, Language, Lemma
from app.services.admin_analytics_service.grammar import get_grammar_lemma_dimensions
from app.services.grammar_catalog_service.catalog_upsert import upsert_catalog_for_pair
from app.services.grammar_catalog_service.pair import (
    GrammarPair,
    parse_grammar_pair_stem,
)
from app.services.lemma_response_service import attach_grammar_tags


def _ensure_lang(session: Session, code: str, name: str) -> None:
    if session.get(Language, code) is None:
        session.add(Language(code=code, name=name))
        session.flush()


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
        session.add(
            GrammarArticle(
                grammar_catalog_id=int(en_cat.id),
                language_code="en",
                title="Articles",
                description="LLM article blurb",
                text="body",
            )
        )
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
        )
        nl_cat = GrammarCatalog(
            native_language_code="nl",
            learning_language_code="it",
            name="morphology.articles.nl",
            description="d",
            example="e",
            cefr="A1",
            step=1,
        )
        session.add(en_cat)
        session.add(nl_cat)
        session.flush()
        session.add(
            GrammarArticle(
                grammar_catalog_id=int(en_cat.id),
                language_code="en",
                title="English articles",
                description="d",
                text="body",
            )
        )
        session.add(
            GrammarArticle(
                grammar_catalog_id=int(nl_cat.id),
                language_code="nl",
                title="Nederlandse lidwoorden",
                description="d",
                text="body",
            )
        )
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


def test_grammar_articles_job_uses_catalog_pair_not_users(client, monkeypatch):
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

    with Session(engine) as session:
        article = session.exec(
            select(GrammarArticle).where(GrammarArticle.grammar_catalog_id == catalog_id)
        ).first()
        assert article is not None
        assert article.language_code == "en"
        assert article.title == "Job title"
        assert article.text == "Article body"
