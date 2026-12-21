"""A scheduled prefill's work list: what the Cards tab's generate button would make under the
job's params (``admin_cards.candidates``, ordered by ``admin_cards.priority``), so the cron and
the button make the same things first.

First everything users have: a language (lemmas) or language pair (breakdowns) on the topics some
user of it follows or owns. When that is less than a run can make, the run goes on with what no
user has, in the same order (missing first, then more speakers where users would count)."""

from __future__ import annotations

from dataclasses import replace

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
    """The job's params as the Cards tab's filters, only languages with users. Raises ValueError
    for an unknown topic."""
    topic_ids = sorted(resolve_topic_filter(session, topics)) if topics else []
    return CardsFilter.build(topic_ids=topic_ids, languages=languages, user_languages=True)


def scheduled_items(
    kind: JobKind,
    *,
    topics: list[str | int] | None = None,
    languages: list[str] | None = None,
    max_items: int | None = None,
) -> list[tuple]:
    """Every candidate in languages (pairs) with users, in order; with ``max_items`` (the run's),
    when those are fewer than the run may use (``max_items`` made plus as many failed: twice it),
    then the others up to that many. The job makes them until ``max_items`` succeeded."""
    with Session(engine) as session:
        f = scheduled_filter(session, topics=topics, languages=languages)
        items = candidates_for(session, kind, f)
        room = 2 * max_items if max_items is not None else None
        if room is None or len(items) >= room or kind == "image":
            return items
        return candidates_for(session, kind, replace(f, user_languages=False), room)[:room]
