"""Generate or regenerate a grammar catalog article via Gemini."""
from __future__ import annotations

from datetime import datetime
from typing import Optional

from sqlmodel import Session

from app.models.grammar_catalog import (
    DEFAULT_GRAMMAR_GENERATION_MODEL,
    GrammarCatalog,
    catalog_has_article,
)
from app.models.language import Language
from app.services.grammar_catalog_service.quiz import clear_quiz_for_catalog
from app.services.llm_service import call_gemini_api
from app.services.platform_config import get_gemini_grammar_article_temperature

# Articles include markdown tables; the default 4096 cap truncates JSON (MAX_TOKENS).
ARTICLE_MAX_OUTPUT_TOKENS = 16384


class ArticleGenerationError(Exception):
    """Gemini failed or returned an unusable article payload."""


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
Feature name: {feature_name}
Feature description: {feature_description}
CEFR: {cefr}

Instruction:
Write a engaging, exhaustive to the point article about this feature of language T. Write it in language N, for native speakers (so article should be written in language N). Make it concise but exhaustive, max 3 subparts, short titles. Context is an article for a language learning app. Don't use emojis or other typical llm things. Use full sentences and tables (prefer narrow over wide ones, choose phone format) when needed. Refrain from using bullets or block quotes. Use markdown format, the text will be stored in a db. Wrap every language-T word, form, or short example in inline backticks (like `la casa`) so they render as badges; do not mark T with italics or quotation marks. Language N stays as normal prose. Also generate a short 1-2 sentence description, also writtin in language N. Also translate the feature name in language N.

Language N (full name): {n_name}

For output, put this json format:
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
    generation_model: str,
    *,
    clear_quiz: bool,
) -> tuple[str, str, str]:
    """Write title/description/text onto ``catalog``. Optionally wipe the quiz bank."""
    validated = validate_article_llm_output(llm_data)
    if validated is None:
        raise ArticleGenerationError("invalid JSON output")
    desc, text, feature_title = validated
    catalog.title = feature_title
    catalog.article_description = desc
    catalog.text = text
    catalog.article_model = generation_model
    catalog.article_time_inserted = datetime.utcnow()
    if clear_quiz:
        clear_quiz_for_catalog(session, catalog)
    return desc, text, feature_title


def regenerate_article_preserving_quiz(session: Session, catalog: GrammarCatalog) -> None:
    """Overwrite the article body; leave grammar_question rows untouched."""
    if not catalog_has_article(catalog):
        raise ValueError("Grammar article not found")

    t_name = _language_name(session, catalog.learning_language_code)
    n_name = _language_name(session, catalog.native_language_code)
    generation_model = str(catalog.model or "").strip() or DEFAULT_GRAMMAR_GENERATION_MODEL
    prompt = build_article_prompt(
        t_name=t_name,
        n_name=n_name,
        feature_name=str(catalog.name or ""),
        feature_description=str(catalog.description or ""),
        cefr=str(catalog.cefr or ""),
    )
    try:
        llm_data, _usage = call_gemini_api(
            prompt=prompt,
            system_instruction=None,
            model_name=generation_model,
            temperature=get_gemini_grammar_article_temperature(),
            max_output_tokens=ARTICLE_MAX_OUTPUT_TOKENS,
            response_mime_type_json=True,
        )
    except Exception as exc:
        raise ArticleGenerationError(str(exc)) from exc
    apply_article_llm_output(
        session,
        catalog,
        llm_data,
        generation_model,
        clear_quiz=False,
    )


def _language_name(session: Session, code: str | None) -> str:
    normalized = str(code or "").strip().lower()
    if not normalized:
        return ""
    lang = session.get(Language, normalized)
    return lang.name if lang else normalized.upper()
