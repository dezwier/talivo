"""Prompt and validation for grammar article generation."""
from __future__ import annotations

from app.services.grammar_catalog_service.article_generate import (
    build_article_prompt,
    validate_article_llm_output,
)
from app.services.grammar_catalog_service.course_context import CourseContext, CourseLesson


def _prompt(**overrides: object) -> str:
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
    assert "Italian grammar course" in prompt
    assert "native speaker of Dutch" in prompt
    assert "morphology.article.definite_forms" in prompt
    assert "Bepaalde lidwoorden" in prompt
    assert "CEFR A1" in prompt
    assert '"description"' in prompt
    assert '"text"' in prompt
    assert '"feature_title"' in prompt
    assert "Return ONLY valid JSON" in prompt
    assert "`la casa`" in prompt
    assert "at most 3 sections" in prompt
    assert "250-450 words" in prompt
    assert "mistakes Dutch speakers" in prompt
    assert "{" not in prompt.split("Return ONLY")[0]  # every placeholder filled


def test_article_prompt_requires_complete_narrow_tables():
    prompt = _prompt()
    assert "A table is complete for what" in prompt
    assert "never a sample of rows" in prompt
    assert "at most 4 columns" in prompt


def test_article_prompt_places_the_lesson_in_its_course():
    ctx = CourseContext(
        step=12,
        total=104,
        before=[CourseLesson(9, "A1", "morphology.article.indefinite", "Onbepaalde lidwoorden.")],
        after=[CourseLesson(30, "A2", "morphology.article.partitive", "Delen met del, della.")],
    )
    prompt = _prompt(example="Il libro è sul tavolo.", context=ctx)
    assert "Lesson 12 of 104, CEFR A1" in prompt
    assert "Example from the course plan: Il libro è sul tavolo." in prompt
    assert "- 9. morphology.article.indefinite (A1): Onbepaalde lidwoorden." in prompt
    assert "do not teach them again" in prompt
    assert "- 30. morphology.article.partitive (A2): Delen met del, della." in prompt
    assert "leave these out" in prompt


def test_article_prompt_without_context_has_no_course_lists():
    prompt = _prompt()
    assert "earlier lessons" not in prompt
    assert "later lessons" not in prompt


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
