"""A scheduled prefill's work list: what the Cards tab's generate button would make under the
job's params (``admin_cards.candidates``, ordered by ``admin_cards.priority``), so the cron and
the button make the same things first."""

from __future__ import annotations

from sqlmodel import Session

from app.core.database import engine
from app.crons.topic_filter import resolve_topic_filter
from app.services.admin_cards.candidates import JobKind, candidates_for
from app.services.admin_cards.filters import CardsFilter


def scheduled_filter(
    session: Session,
    *,
    topics: list[str | int] | None = None,
    languages: list[str] | None = None,
) -> CardsFilter:
    """The job's params as the Cards tab's filters. Raises ValueError for an unknown topic."""
    topic_ids = sorted(resolve_topic_filter(session, topics)) if topics else []
    return CardsFilter.build(topic_ids=topic_ids, languages=languages, user_languages=True)


def scheduled_items(
    kind: JobKind,
    *,
    topics: list[str | int] | None = None,
    languages: list[str] | None = None,
) -> list[tuple]:
    """Every candidate, in order; the job makes them until ``max_items`` succeeded."""
    with Session(engine) as session:
        return candidates_for(session, kind, scheduled_filter(session, topics=topics, languages=languages))
