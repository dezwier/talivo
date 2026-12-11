"""Prompt and validation for grammar article generation."""
from __future__ import annotations

from app.services.grammar_catalog_service.article_generate import (
    build_article_prompt,
    validate_article_llm_output,
)


def _prompt(**overrides: str) -> str:
    kwargs = {
        "t_name": "Italian",
        "n_name": "Dutch",
        "feature_name": "morphology.article.definite_forms",
        "feature_description": "Bepaalde lidwoorden bij gewone zelfstandige naamwoorden.",
        "cefr": "A1",
    }
    kwargs.update(overrides)
    return build_article_prompt(**kwargs)


def test_article_prompt_includes_pair_feature_and_json_shape():
    prompt = _prompt()
    assert "Language T (full name): Italian" in prompt
    assert "Language N (full name): Dutch" in prompt
    assert "morphology.article.definite_forms" in prompt
    assert "Bepaalde lidwoorden" in prompt
    assert "CEFR: A1" in prompt
    assert '"description"' in prompt
    assert '"text"' in prompt
    assert '"feature_title"' in prompt
    assert "Return ONLY valid JSON" in prompt
    assert "`la casa`" in prompt
    assert "at most 3 sections" in prompt
    assert "250-450 words" in prompt


def test_article_prompt_requires_exhaustive_tables_for_the_topic():
    prompt = _prompt()
    assert "When you include a table, it must be exhaustive for THIS feature" in prompt
    assert "every main form, rule, and common example" in prompt
    assert "topic of this article" in prompt
    assert "Do not sample a few representative rows and omit the rest" in prompt
    assert "Missing a common cell is a bug" in prompt
    assert "do not drop table rows to stay short" in prompt
    assert "Prefer one complete narrow table over a partial table" in prompt
    assert "Use tables when they help" in prompt
    assert "phone format" in prompt


def test_validate_article_llm_output_accepts_title_alias():
    assert validate_article_llm_output(
        {
            "description": " Short blurb. ",
            "text": "## Forms\n\n`la` is feminine.",
            "title": " Bepaalde lidwoorden ",
        }
    ) == (
        "Short blurb.",
        "## Forms\n\n`la` is feminine.",
        "Bepaalde lidwoorden",
    )


def test_validate_article_llm_output_rejects_empty_or_non_dict():
    assert validate_article_llm_output(None) is None
    assert validate_article_llm_output([]) is None
    assert validate_article_llm_output({"description": "", "text": "x", "feature_title": "y"}) is None
    assert validate_article_llm_output({"description": "x", "text": "y"}) is None
