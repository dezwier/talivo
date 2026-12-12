"""Which grammar breakdowns a card shows, and which a model may make, as SQL.

A card shows only the notes of the model whose lemma version it shows (``pinned_orders``): notes
are about that text. So the newest model makes notes only for lemmas whose text it wrote (or
that have no version: a person typed them); notes it made for a lemma only an older model wrote
would never be seen. The admin's counts and generate, and the nightly prefill, use these.
"""

from __future__ import annotations

from typing import Any

from sqlalchemy import and_, case, exists, func, literal, or_, select

from app.models.models import GrammarBreakdown, Lemma, LemmaVersion
from app.services.ai_model_service import current_model, model_order


def model_rank(col: Any, order: list[str]) -> Any:
    """The position of ``col``'s model in ``order``; ``len(order)`` when it is not on it."""
    if not order:
        return literal(0)
    return case(*[(col == model, i) for i, model in enumerate(order)], else_=len(order))


def newest_text_clause(lemma_id: Any = Lemma.id) -> Any:
    """The lemma's text is the newest text model's, or no model wrote it."""
    newest = exists().where(LemmaVersion.lemma_id == lemma_id, LemmaVersion.model == current_model("text"))
    anyone = exists().where(LemmaVersion.lemma_id == lemma_id)
    return or_(newest.correlate_except(LemmaVersion), ~anyone.correlate_except(LemmaVersion))


def visible_breakdown_clause(gb: Any = GrammarBreakdown, lemma_id: Any = Lemma.id) -> Any:
    """``gb`` is the model of the lemma version shown with the newest order, or the lemma has no
    version and ``gb``'s model is on the admin's list."""
    order = model_order("text")
    shown = (
        select(func.min(model_rank(LemmaVersion.model, order)))
        .where(LemmaVersion.lemma_id == lemma_id)
        .correlate_except(LemmaVersion)  # the lemma of the query this sits in, however deep
        .scalar_subquery()
    )
    rank = model_rank(gb.model, order)
    return and_(rank < len(order), or_(shown.is_(None), rank == shown))
