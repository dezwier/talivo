"""What every generator makes, and in which order: the nightly prefills (image, lemma, grammar
breakdown) and the Cards tab's generate buttons list their work through ``candidates`` and
order it here, so a button and a night of the cron make the same things first.

Scope (``candidates``): what the newest model has not made yet, under the filters (the button's
sidebar, the cron's params). With "only languages and topics with users", only a language
(lemmas) or language pair (cards) on topics some user of it follows or owns
(``filters.topic_users``); a candidate's users are those. The crons take those first
and, when a run has room left, go on with the languages (pairs) no user has
(``app.crons.prefill_scope``).

Order, most significant first:
0. a language (pair) on topics its users have before what no user has;
1. with users: more of them first, counting the users of the language (pair) who have the topic
   (a concept on several topics: its most followed one). Nothing else comes before that;
2. concepts on a public topic;
3. the lower level: A1.1 before A1.2 before A2 (the concept's lowest topic; with a topic filter
   only the filter's topics count, so one filtered topic leaves this out);
4. missing before made by an older model; older: the older model first;
5. without users: more speakers first (a pair: of its learning language, then of its native
   language);
6. ties between languages (pairs) take turns: one of each, then the next of each, so a run that
   stops at its maximum leaves them about equally far; within a turn, the language with more
   speakers first (a pair: its learning language's, then its native language's); within a
   language, by id.
"""

from __future__ import annotations

from collections import defaultdict
from dataclasses import dataclass, field

from sqlalchemy import select
from sqlmodel import Session

from app.crons.topic_filter import topic_level_key
from app.models.models import ConceptTopic, Topic
from app.services.admin_cards.filters import (
    CardsFilter,
    users_by_language,
    users_by_pair,
)

CHUNK = 5000
NO_TOPIC = (1, topic_level_key(None))


@dataclass(frozen=True)
class Candidate:
    """One thing to make. ``item`` is what the prefill job gets."""

    item: tuple
    concept_id: int
    missing: bool  # nothing made yet; else an older model made it
    model_rank: int = 0  # older: the newest model it has, its place in model_order (higher: older)
    users: int = 0  # users of its language (lemma) or pair (card) who have one of its topics
    speakers: int = 0  # speakers of its language (lemma) or learning language (card)
    group: str = field(default="")  # its language or pair: tied ones take turns
    native_speakers: int = 0  # a card's: speakers of its explanation language, after ``speakers``


def language_users(session: Session) -> dict[str, int]:
    """Language -> users who speak or learn it."""
    return {code: c["native"] + c["learning"] for code, c in users_by_language(session).items()}


def pair_users(session: Session) -> dict[tuple[str, str], int]:
    """(learning language, native language) -> users with that pair."""
    return {(learning, native): n for (native, learning), n in users_by_pair(session).items()}


def topic_order(session: Session, f: CardsFilter, concept_ids: list[int]) -> dict[int, tuple]:
    """Concept id -> (0 on a public topic else 1, the level of its lowest such topic)."""
    names: dict[int, dict[bool, list[str]]] = defaultdict(lambda: {True: [], False: []})
    ids = sorted(set(concept_ids))
    for start in range(0, len(ids), CHUNK):
        stmt = (
            select(ConceptTopic.concept_id, Topic.name, Topic.visibility)
            .join(Topic, Topic.id == ConceptTopic.topic_id)
            .where(ConceptTopic.concept_id.in_(ids[start:start + CHUNK]))
        )
        if f.topic_ids:
            stmt = stmt.where(Topic.id.in_(f.topic_ids))
        for cid, name, visibility in session.exec(stmt).all():
            public = str(getattr(visibility, "value", visibility)) == "public"
            names[int(cid)][public].append(name or "")
    out: dict[int, tuple] = {}
    for cid, by_public in names.items():
        public = bool(by_public[True])
        out[cid] = (0 if public else 1, min(topic_level_key(n) for n in by_public[public]))
    return out


def ordered(
    session: Session, f: CardsFilter, candidates: list[Candidate], topics: dict[int, tuple] | None = None,
) -> list[tuple]:
    """The candidates' items in the order to make them (``topics``: ``topic_order`` of their
    concepts, when the caller has it)."""
    if topics is None:
        topics = topic_order(session, f, [c.concept_id for c in candidates])

    def tier(c: Candidate) -> tuple:
        work = (topics.get(c.concept_id, NO_TOPIC), 0 if c.missing else 1, -c.model_rank)
        if c.users > 0:  # the topic's users of the language (pair) decide before anything else
            return (0, -c.users, *work, 0, 0)
        return (1, 0, *work, -c.speakers, -c.native_speakers)

    # Within a tier, each language's (pair's) n-th item comes before anyone's (n+1)-th.
    turns: dict[tuple, int] = defaultdict(int)
    keyed = []
    for c in sorted(candidates, key=lambda c: (tier(c), c.group, c.item)):
        t = tier(c)
        turn = turns[(t, c.group)]
        turns[(t, c.group)] += 1
        keyed.append(((t, turn, -c.speakers, -c.native_speakers, c.group, c.item), c.item))
    return [item for _key, item in sorted(keyed, key=lambda k: k[0])]
