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
from app.services.grammar_catalog_service.quiz_store import clear_quiz_for_catalog
from app.services.llm_service import CARD_REASONING, call_llm_json

# Articles include markdown tables; the default 4096 cap truncates JSON (MAX_TOKENS).
ARTICLE_MAX_OUTPUT_TOKENS = 16384


class ArticleGenerationError(Exception):
    """The LLM failed or returned an unusable article payload."""


_ARTICLE_TABLES = """\
Tables:
Use tables when they help (forms, paradigms, contrasts, selection rules). Prefer narrow over wide ones (phone format).
When you include a table, it must be exhaustive for THIS feature: every main form, rule, and common example that belongs to the topic of this article. Cover the full set this lesson is about (all persons, genders, numbers, cases, articles, tense/mood cells, or contrast pairs the feature uses). Typical exceptions that are part of this topic belong in the table.
Do not sample a few representative rows and omit the rest. Missing a common cell is a bug. Prose stays concise; do not drop table rows to stay short. Prefer one complete narrow table over a partial table or cherry-picked examples only in prose.
"""


def build_article_prompt(
    *,
    t_name: str,
    n_name: str,
    feature_name: str,
    feature_description: str,
    cefr: str,
) -> str:
    """Prompt used by the grammar_articles cron and admin regenerate."""
    return f"""Language T (full name): {t_name}
Language N (full name): {n_name}
Feature name: {feature_name}
Feature description: {feature_description}
CEFR: {cefr}

Instruction:
Write an article about this feature of language T for a language learning app, in language N, for native speakers of language N. Be clear and to the point: about 250-450 words of prose, at most 3 sections with short titles, plus the tables the feature needs. Cover the whole feature; keep the prose short rather than leaving things out. Use full sentences in markdown; no bullets, block quotes or emojis. Wrap every language-T word, form, or short example in inline backticks (like `la casa`) so they render as badges; do not mark T with italics or quotation marks. Language N stays as normal prose. Also write a 1-2 sentence description in language N, and the feature name translated into language N.

{_ARTICLE_TABLES.strip()}

Output JSON:
{{"description": description, "text": article, "feature_title": feature_title}}

Return ONLY valid JSON (no markdown, no code fences, no extra text)."""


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
