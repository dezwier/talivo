"""Generate or regenerate a grammar catalog article via the LLM."""
from __future__ import annotations

from typing import Optional

from sqlmodel import Session

from app.models.grammar_catalog import GrammarCatalog, catalog_has_article
from app.models.language import Language
from app.services.grammar_catalog_service.article_versions import (
    generating_model,
    store_article,
)
from app.services.grammar_catalog_service.course_context import (
    CourseContext,
    course_context,
    format_lessons,
)
from app.services.grammar_catalog_service.quiz_store import clear_quiz_for_catalog
from app.services.llm_service import CARD_REASONING, call_llm_json

# Articles include markdown tables; the default 4096 cap truncates JSON (MAX_TOKENS).
ARTICLE_MAX_OUTPUT_TOKENS = 16384


class ArticleGenerationError(Exception):
    """The LLM failed or returned an unusable article payload."""


def build_article_prompt(
    *,
    t_name: str,
    n_name: str,
    feature_name: str,
    feature_description: str,
    cefr: str,
    example: str = "",
    context: CourseContext | None = None,
) -> str:
    """Prompt used by the grammar_articles cron and admin regenerate."""
    ctx = context or CourseContext()
    place = f"Lesson {ctx.step} of {ctx.total}" if ctx.step and ctx.total else "Lesson"
    lines = [
        f"You are writing one lesson of the {t_name} grammar course in a language-learning app.",
        f"The learner is a native speaker of {n_name}; the lesson is written in {n_name}.",
        "",
        f"{place}, CEFR {cefr}: {feature_name}",
        f"What it covers: {feature_description}",
    ]
    if example.strip():
        lines.append(f"Example from the course plan: {example.strip()}")
    if ctx.before:
        lines += [
            "",
            "Taught in earlier lessons (the learner knows these: build on them, refer back in a few "
            "words, do not teach them again):",
            format_lessons(ctx.before),
        ]
    if ctx.after:
        lines += [
            "",
            "Taught in later lessons (leave these out; name one in a phrase at most):",
            format_lessons(ctx.after),
        ]
    lines += ["", _ARTICLE_INSTRUCTIONS.format(t=t_name, n=n_name, cefr=cefr)]
    return "\n".join(lines)


_ARTICLE_INSTRUCTIONS = """\
Goal: after this lesson the learner can recognise and use this point of {t}. Cover exactly what the \
lesson covers, all of it: what it is, when it is used, its forms, and the mistakes {n} speakers \
typically make (compare with {n} where that helps).

Form:
- 250-450 words of prose in {n}: a short opening paragraph, then at most 3 sections, each under a \
"## " heading with a short title. Full sentences; no bullet lists, block quotes or emojis.
- Examples: short everyday {t} sentences with words a {cefr} learner knows, each followed by its \
meaning in {n} in parentheses. Use new examples, not only the one from the plan.
- Wrap every {t} word, form or example in backticks (like `la casa`) so it shows as a badge; never \
mark {t} with italics or quotation marks. {n} stays plain text.

Tables: use them for forms, paradigms, contrasts and selection rules. A table is complete for what \
this lesson covers: every person, number, gender, case, class or contrast pair it covers, and the \
common exceptions; never a sample of rows. Keep tables narrow for a phone (at most 4 columns): \
two narrow tables rather than one wide or partial one. Tables do not count towards the words.

Accuracy: state only forms and rules of standard {t} you are sure of. Where usage varies \
(region, register), say so rather than picking one.

Also write "feature_title": the lesson's title in {n} (2-6 words), and "description": 1-2 \
sentences in {n} on what the learner will be able to do.

Return ONLY valid JSON (no markdown fences, no extra text):
{{"feature_title": "...", "description": "...", "text": "the lesson in markdown"}}"""


def validate_article_llm_output(llm_data: object) -> Optional[tuple[str, str, str]]:
    if not isinstance(llm_data, dict):
        return None
    desc = llm_data.get("description")
    text = llm_data.get("text")
    feature_title = llm_data.get("feature_title")
    if feature_title is None:
        feature_title = llm_data.get("title")

    if not isinstance(desc, str) or not isinstance(text, str) or not isinstance(feature_title, str):
        return None
    desc = desc.strip()
    text = text.strip()
    feature_title = feature_title.strip()
    if not desc or not text or not feature_title:
        return None
    return desc, text, feature_title


def apply_article_llm_output(
    session: Session,
    catalog: GrammarCatalog,
    llm_data: object,
    generation_model: str | None,
    *,
    clear_quiz: bool,
) -> tuple[str, str, str]:
    """Store the article as ``generation_model``'s version of ``catalog`` (else the current
    text model's), replacing only that model's version. With ``clear_quiz``, a replaced
    version's quiz is dropped too (it was made from the old text); other models' articles
    and quizzes always stay."""
    validated = validate_article_llm_output(llm_data)
    if validated is None:
        raise ArticleGenerationError("invalid JSON output")
    desc, text, feature_title = validated
    model = generating_model(generation_model)
    _version, replaced = store_article(
        session, catalog, model, title=feature_title, description=desc, text=text
    )
    if clear_quiz and replaced:
        clear_quiz_for_catalog(session, catalog, model=model)
    return desc, text, feature_title


def regenerate_article_preserving_quiz(session: Session, catalog: GrammarCatalog) -> None:
    """Rewrite the current text model's version of the article; leave every quiz untouched."""
    if not catalog_has_article(catalog):
        raise ValueError("Grammar article not found")

    t_name = _language_name(session, catalog.learning_language_code)
    n_name = _language_name(session, catalog.native_language_code)
    prompt = build_article_prompt(
        t_name=t_name,
        n_name=n_name,
        feature_name=str(catalog.name or ""),
        feature_description=str(catalog.description or ""),
        cefr=str(catalog.cefr or ""),
        example=str(catalog.example or ""),
        context=course_context(session, catalog),
    )
    try:
        llm_data, usage = call_llm_json(
            prompt=prompt,
            max_output_tokens=ARTICLE_MAX_OUTPUT_TOKENS,
            feature="grammar_article",
            reasoning=CARD_REASONING,
        )
    except Exception as exc:
        raise ArticleGenerationError(str(exc)) from exc
    apply_article_llm_output(
        session,
        catalog,
        llm_data,
        usage.get("model_name"),
        clear_quiz=False,
    )


def _language_name(session: Session, code: str | None) -> str:
    normalized = str(code or "").strip().lower()
    if not normalized:
        return ""
    lang = session.get(Language, normalized)
    return lang.name if lang else normalized.upper()
