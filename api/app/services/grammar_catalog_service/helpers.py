"""Shared helpers for grammar catalog read/favorite state."""

from app.models.grammar_catalog import GrammarCatalog
from app.models.user_grammar import UserGrammar
from app.services.user_grammar_service import article_read_from_row

__all__ = [
    "feature_article_description",
    "feature_article_favorite",
    "feature_article_read",
    "feature_article_title",
    "feature_name_fallback_title",
]


def feature_name_fallback_title(name: str) -> str:
    """Title-case the last dotted YAML name segment when no LLM title exists."""
    parts = [
        p.replace("_", " ").replace("-", " ").strip()
        for p in str(name or "").split(".")
    ]
    parts = [p for p in parts if p]
    if not parts:
        return ""
    return " ".join(
        (w[:1].upper() + w[1:].lower()) if w else w
        for w in parts[-1].split()
    )


def feature_article_title(feature: GrammarCatalog) -> str:
    """LLM article title when present; otherwise a readable YAML name."""
    text = str(feature.title or "").strip()
    if text:
        return text
    return feature_name_fallback_title(feature.name)


def feature_article_description(feature: GrammarCatalog) -> str:
    """Prefer the LLM article blurb; otherwise the YAML native-language description."""
    text = str(feature.article_description or "").strip()
    if text:
        return text
    return str(feature.description or "").strip()


def feature_article_read(
    feature_id: int | None,
    has_article: bool,
    user_grammar_by_catalog_id: dict[int, UserGrammar],
) -> bool:
    if feature_id is None or not has_article:
        return False
    ug = user_grammar_by_catalog_id.get(int(feature_id))
    if ug is None:
        return False
    return article_read_from_row(ug)


def feature_article_favorite(
    feature_id: int | None,
    has_article: bool,
    user_grammar_by_catalog_id: dict[int, UserGrammar],
) -> bool:
    if feature_id is None or not has_article:
        return False
    ug = user_grammar_by_catalog_id.get(int(feature_id))
    if ug is None:
        return False
    return bool(ug.is_favorite)
