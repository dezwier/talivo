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
screens and jobs keep the shared table. A language without its own order gets the shared rows.
"""

from __future__ import annotations

from typing import Optional

from sqlalchemy import and_, func, literal, select, union_all

from app.models.concept_topic import ConceptTopic
from app.models.lemma import Lemma
from app.models.pack_language_order import PackLanguageOrder

PACK_SIZE = 100
UNPLACED_POSITION = PACK_SIZE + 1


def pack_links(language: Optional[str]):
    """``concept_topic`` as ``language`` sees it; the table itself without a language."""
    links = ConceptTopic.__table__
    code = (language or "").strip().lower()
    if not code:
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
