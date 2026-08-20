"""Shared helpers for grammar catalog read/favorite state."""

from app.models.user_grammar import UserGrammar
from app.services.user_grammar_service import article_read_from_row

__all__ = [
    "feature_article_favorite",
    "feature_article_read",
]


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
