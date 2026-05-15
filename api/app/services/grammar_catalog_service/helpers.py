"""Shared helpers for grammar catalog read/favorite state."""

from app.models.grammar_article import GrammarArticle
from app.models.user_grammar import UserGrammar
from app.services.user_grammar_service import article_read_from_row

__all__ = [
    "feature_article_favorite",
    "feature_article_read",
]


def feature_article_read(
    feature_id: int | None,
    articles_by_catalog_id: dict[int, GrammarArticle],
    user_grammar_by_article_id: dict[int, UserGrammar],
) -> bool:
    if feature_id is None:
        return False
    art = articles_by_catalog_id.get(int(feature_id))
    if art is None or art.id is None:
        return False
    ug = user_grammar_by_article_id.get(int(art.id))
    if ug is None:
        return False
    return article_read_from_row(ug)


def feature_article_favorite(
    feature_id: int | None,
    articles_by_catalog_id: dict[int, GrammarArticle],
    user_grammar_by_article_id: dict[int, UserGrammar],
) -> bool:
    if feature_id is None:
        return False
    art = articles_by_catalog_id.get(int(feature_id))
    if art is None or art.id is None:
        return False
    ug = user_grammar_by_article_id.get(int(art.id))
    if ug is None:
        return False
    return bool(ug.is_favorite)
