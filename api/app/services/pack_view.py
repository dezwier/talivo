"""The cards of the vocab packs as one learning language sees them.

The shared order is ``concept_topic``: every language learns a level's cards in the same order,
in the same packs. A language can have its own order of a level instead: each of its lemmas has
a place in the level (``lemma.pack_place``, from 1), and ``pack_language_order`` lists the
level's packs with the places each holds (100 a pack). For that language:

- a card is in the pack that holds its place, at ``place - first_place + 1``;
- a card of the level without a place (no lemma yet, or one made after the order) is in the
  level's last pack, after its other cards;
- cards never leave their level, and every other deck is as in ``concept_topic``.

``pack_links(language)`` is ``concept_topic`` read that way (concept_id, topic_id, position).
What a learner sees or learns reads it: lessons, the dictionary, exports, Premium locks. Admin
screens and jobs keep the shared table. A language without its own order gets the table itself,
so nothing changes for it, speed included.

Which languages have an order changes only when one is loaded (a migration, before the API
starts), so the list is read once a minute at most (``ordered_languages``).
"""

from __future__ import annotations

import time
from typing import Optional

from sqlalchemy import and_, func, literal, select, union_all
from sqlmodel import Session

from app.models.concept_topic import ConceptTopic
from app.models.lemma import Lemma
from app.models.pack_language_order import PackLanguageOrder

PACK_SIZE = 100
UNPLACED_POSITION = PACK_SIZE + 1
_KEEP_SECONDS = 60.0
_ordered: tuple[float, frozenset[str]] | None = None


def ordered_languages() -> frozenset[str]:
    """The languages with an order of their own."""
    global _ordered
    now = time.monotonic()
    if _ordered is None or now - _ordered[0] > _KEEP_SECONDS:
        from app.core.database import engine

        with Session(engine) as session:
            codes = session.execute(select(PackLanguageOrder.language_code).distinct()).scalars().all()
        _ordered = (now, frozenset(str(code).lower() for code in codes))
    return _ordered[1]


def forget_ordered_languages() -> None:
    """Read the list again at the next use (an order was loaded; tests)."""
    global _ordered
    _ordered = None


def pack_language(language: Optional[str]) -> Optional[str]:
    """``language`` as stored, when it has an order of its own; else None."""
    code = (language or "").strip().lower()
    return code if code and code in ordered_languages() else None


def pack_links(language: Optional[str]):
    """``concept_topic`` as ``language`` sees it; the table itself without a language, and for
    a language without an order of its own."""
    links = ConceptTopic.__table__
    code = pack_language(language)
    if code is None:
        return links
    lemma = Lemma.__table__
    packs = PackLanguageOrder.__table__
    pack = packs.alias("pack_of_place")
    last = packs.alias("last_pack")

    # The level's cards: those in one of its packs in the shared order.
    members = (
        select(links.c.concept_id, packs.c.band)
        .join(packs, packs.c.topic_id == links.c.topic_id)
        .where(packs.c.language_code == code)
        .distinct()
        .subquery("level_cards")
    )
    places = (
        select(lemma.c.concept_id, func.min(lemma.c.pack_place).label("place"))
        .where(lemma.c.language_code == code, lemma.c.pack_place.isnot(None))
        .group_by(lemma.c.concept_id)
        .subquery("places")
    )

    def placed(*columns):
        return (
            select(*columns)
            .select_from(members)
            .join(places, places.c.concept_id == members.c.concept_id)
            .join(
                pack,
                and_(
                    pack.c.language_code == code,
                    pack.c.band == members.c.band,
                    places.c.place >= pack.c.first_place,
                    places.c.place < pack.c.first_place + PACK_SIZE,
                ),
            )
        )

    other_decks = select(links.c.concept_id, links.c.topic_id, links.c.position).where(
        links.c.topic_id.not_in(select(packs.c.topic_id).where(packs.c.language_code == code))
    )
    with_place = placed(
        members.c.concept_id,
        pack.c.topic_id,
        (places.c.place - pack.c.first_place + 1).label("position"),
    )
    without_place = (
        select(members.c.concept_id, last.c.topic_id, literal(UNPLACED_POSITION).label("position"))
        .select_from(members)
        .join(
            last,
            and_(last.c.language_code == code, last.c.band == members.c.band, last.c.is_last),
        )
        .where(members.c.concept_id.not_in(placed(members.c.concept_id)))
    )
    return union_all(other_decks, with_place, without_place).subquery("pack_links")
