"""A scheduled prefill's work list: what the Cards tab's generate button would make under the
job's params (``admin_cards.candidates``, ordered by ``admin_cards.priority``), so the cron and
the button make the same things first.

Only what users have: a language (lemmas) or language pair (breakdowns) on the topics some user
of it follows or owns. A scheduled run never makes anything else, also when it runs out of work;
what no user has is made only from the admin, with "Only with users" off. That box is the one
difference between a manual run and the cron."""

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
    """Every candidate in languages (pairs) on topics their users have, in order; nothing else,
    whatever room the run has (``max_items`` is the job's to stop at)."""
    with Session(engine) as session:
        f = scheduled_filter(session, topics=topics, languages=languages)
        return candidates_for(session, kind, f)
