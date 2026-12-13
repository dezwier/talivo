"""Give every vocab pack card its place, with the December 2026 corrections.

order.tsv lists every pack card in its final pack, group and order (pack, group, id, term).
A row with id ``new`` is a card to create (details in new_cards.tsv) or, when the pack
already holds an unlisted card with that word, that card. deletes.tsv lists cards to delete
(grammar-only meanings and exact duplicates). edits.tsv gives a card a new meaning.

What it does, in one transaction:

1. Deletes the cards of deletes.tsv, with their translations, audio and user progress.
2. Creates the new cards.
3. Moves every listed card to its pack (out of any other pack) and sets its level.
4. Writes position 1..200 and the group on every pack card. A pack card that is not in
   the list keeps its pack and lands last (reported).

It refuses to apply when a pack does not end at exactly 200 cards, when a listed or deleted
card's word here differs from the list, or when a listed card does not exist.

Dry run by default: prints every change and the pack sizes, and changes nothing. --apply commits.

Run inside the API container (the data files next to this script):
    python scripts/vocab_order/apply_vocab_order.py [--apply]
"""
from __future__ import annotations

import argparse
import csv
import os
import sys
from collections import Counter, defaultdict
from dataclasses import dataclass, field
from datetime import UTC, datetime
from pathlib import Path
from typing import Optional

sys.path.insert(0, os.getcwd())
sys.path.insert(0, "/app")

from sqlmodel import Session, select  # noqa: E402

from app.models.concept import Concept  # noqa: E402
from app.models.concept_topic import ConceptTopic  # noqa: E402
from app.models.enums import TopicVisibility, TopicWordType  # noqa: E402
from app.models.topic import Topic  # noqa: E402
from app.services.concept_service.cefr_topics import (  # noqa: E402
    pack_number,
    parse_cefr_vocab_topic_name,
)
from app.services.concept_service.deletion import (  # noqa: E402
    delete_concept_and_associated_resources_no_commit,
)

HERE = Path(__file__).resolve().parent
PACK_SIZE = 200


@dataclass
class Placement:
    pack: str
    position: int
    group: Optional[str]
    concept_id: Optional[int]  # None: a card to create
    new_card: Optional[dict[str, str]] = None


@dataclass
class Plan:
    lines: list[str] = field(default_factory=list)
    errors: list[str] = field(default_factory=list)
    pack_sizes: dict[str, int] = field(default_factory=dict)
    placements: list[Placement] = field(default_factory=list)
    delete_ids: list[int] = field(default_factory=list)
    edits: dict[int, str] = field(default_factory=dict)  # concept id -> new meaning
    topic_id_by_pack: dict[str, int] = field(default_factory=dict)
    curator_id: Optional[int] = None


def _same(a: Optional[str], b: Optional[str]) -> bool:
    return (a or "").strip().lower() == (b or "").strip().lower()


def _card(concept: Concept) -> str:
    kind = f" [{concept.word_type}]" if concept.word_type else ""
    meaning = f' "{(concept.description or "").strip()[:70]}"' if concept.description else ""
    return f"{concept.id} {concept.term}{kind}{meaning}"


def plan_changes(
    session: Session,
    order: list[dict[str, str]],
    deletes: list[dict[str, str]],
    new_cards: dict[str, dict[str, str]],
    pack_size: int = PACK_SIZE,
    edits: Optional[list[dict[str, str]]] = None,
) -> Plan:
    """Read the live packs and work out every change. Changes nothing."""
    plan = Plan()
    say, fail = plan.lines.append, plan.errors.append

    # Packs are the public word decks named like "A1.3 Vocab"; a user's own deck of that name is not one.
    public_word_decks = select(Topic).where(
        Topic.visibility == TopicVisibility.PUBLIC, Topic.word_type == TopicWordType.WORDS
    ).order_by(Topic.id)
    for topic in session.exec(public_word_decks).all():
        if pack_number(topic.name) is not None and topic.id is not None:
            pack = f"{parse_cefr_vocab_topic_name(topic.name)}.{pack_number(topic.name)}"
            if pack in plan.topic_id_by_pack:
                fail(f"two decks are named '{pack} Vocab': {plan.topic_id_by_pack[pack]} and {topic.id}")
                continue
            plan.topic_id_by_pack[pack] = int(topic.id)
    pack_by_topic_id = {topic_id: pack for pack, topic_id in plan.topic_id_by_pack.items()}

    # Where every pack card is now.
    live_pack: dict[int, str] = {}
    for link in session.exec(
        select(ConceptTopic).where(ConceptTopic.topic_id.in_(list(pack_by_topic_id)))  # type: ignore[attr-defined]
    ).all():
        live_pack[int(link.concept_id)] = pack_by_topic_id[int(link.topic_id)]

    listed_ids = [int(row["id"]) for row in order if row["id"].isdigit()]
    wanted = set(listed_ids) | set(live_pack) | {int(row["id"]) for row in deletes}
    concepts = {
        int(c.id): c
        for c in session.exec(select(Concept).where(Concept.id.in_(list(wanted)))).all()  # type: ignore[attr-defined]
    }
    owners = Counter(concepts[i].user_id for i in live_pack if i in concepts)
    plan.curator_id = owners.most_common(1)[0][0] if owners else None

    # Deletes.
    delete_ids: set[int] = set()
    for row in deletes:
        concept = concepts.get(int(row["id"]))
        if concept is None:
            say(f"delete        {row['id']} {row['term']}: already gone")
        elif not _same(concept.term, row["term"]):
            fail(f"delete {row['id']} is '{concept.term}' here, '{row['term']}' in the list")
        elif int(concept.id) not in live_pack:
            fail(f"delete {row['id']} {concept.term}: not a pack card")
        else:
            delete_ids.add(int(concept.id))
            say(f"delete        {_card(concept)} ({live_pack.get(int(concept.id), '-')}): {row.get('reason', '')}")
    plan.delete_ids = sorted(delete_ids)

    # New meanings (a card narrowed to one sense, like "you" to one person).
    for row in edits or []:
        concept = session.get(Concept, int(row["id"]))
        if concept is None or int(concept.id) not in live_pack:
            fail(f"edit {row['id']} {row['term']}: not a pack card")
        elif not _same(concept.term, row["term"]):
            fail(f"edit {row['id']} is '{concept.term}' here, '{row['term']}' in the list")
        elif (concept.description or "") != row["meaning"]:
            plan.edits[int(concept.id)] = row["meaning"]
            say(f"new meaning   {_card(concept)} -> \"{row['meaning']}\" (its translations keep the old one until regenerated)")

    # Unlisted cards of each pack, by word: what a ``new`` row may refer to (and the strays).
    listed = set(listed_ids)
    unlisted: dict[str, list[Concept]] = defaultdict(list)
    for concept_id, pack in sorted(live_pack.items()):
        if concept_id not in listed and concept_id not in delete_ids and concept_id in concepts:
            unlisted[pack].append(concepts[concept_id])

    # The list, pack by pack, in order.
    next_position: Counter[str] = Counter()
    seen: set[int] = set()
    for row in order:
        pack, group, term = row["pack"], (row.get("group") or "").strip() or None, row["term"]
        if pack not in plan.topic_id_by_pack:
            fail(f"no deck '{pack} Vocab' for {row['id']} {term}")
            continue
        concept: Optional[Concept] = None
        new_card: Optional[dict[str, str]] = None
        if row["id"].isdigit():
            concept = concepts.get(int(row["id"]))
            if concept is None:
                fail(f"{row['id']} {term} ({pack}) does not exist")
                continue
            if int(concept.id) in delete_ids:
                fail(f"{row['id']} {term} is in the list and in the deletes")
                continue
            if int(concept.id) in seen:
                fail(f"{row['id']} {term} is in the list twice")
                continue
            if not _same(concept.term, term):
                fail(f"{row['id']} is '{concept.term}' here, '{term}' in the list")
                continue
            if int(concept.id) not in live_pack:
                fail(f"{row['id']} {term} ({pack}) is not in any pack now")
                continue
        else:
            existing = [c for c in unlisted[pack] if _same(c.term, term)]
            if len(existing) == 1:
                concept = existing[0]
                unlisted[pack].remove(concept)
                say(f"new '{term}' in {pack}: already there as {_card(concept)}, kept")
            elif len(existing) > 1:
                fail(f"new '{term}' in {pack}: {len(existing)} unlisted cards have that word")
                continue
            elif term in new_cards:
                new_card = new_cards[term]
            else:
                fail(f"new '{term}' in {pack}: no such card there and none in new_cards.tsv")
                continue
        next_position[pack] += 1
        if concept is not None:
            seen.add(int(concept.id))
            was = live_pack.get(int(concept.id))
            if was != pack:
                say(f"move          {_card(concept)}: {was or 'no pack'} -> {pack} ({group})")
        else:
            say(f"new card      {term} [{new_card['type']}] \"{new_card['meaning']}\" -> {pack} ({group})")
        plan.placements.append(
            Placement(pack, next_position[pack], group, int(concept.id) if concept else None, new_card)
        )

    # Pack cards the list does not know: they keep their pack, last.
    for pack in sorted(unlisted):
        for concept in unlisted[pack]:
            next_position[pack] += 1
            say(f"not in the list, last in {pack}: {_card(concept)}")
            plan.placements.append(Placement(pack, next_position[pack], None, int(concept.id)))

    created = sum(1 for place in plan.placements if place.concept_id is None)
    if created:
        say(f"{created} new cards have no translations yet: the nightly prefill makes them, "
            "or generate them on the admin's Cards page")

    plan.pack_sizes = {pack: next_position[pack] for pack in sorted(plan.topic_id_by_pack) if next_position[pack]}
    for pack, size in plan.pack_sizes.items():
        if size != pack_size:
            fail(f"{pack} has {size} cards, not {pack_size}")
    return plan


def apply_plan(session: Session, plan: Plan) -> None:
    """Carry out a plan without errors. The caller commits."""
    if plan.errors:
        raise ValueError(f"{len(plan.errors)} errors: nothing applied")
    now = datetime.now(UTC).replace(tzinfo=None)
    for concept_id in plan.delete_ids:
        delete_concept_and_associated_resources_no_commit(session, concept_id)
    session.flush()

    for concept_id, meaning in plan.edits.items():
        concept = session.get(Concept, concept_id)
        concept.description = meaning
        concept.updated_at = now
        session.add(concept)

    pack_topic_ids = set(plan.topic_id_by_pack.values())
    for place in plan.placements:
        band = place.pack.split(".")[0]
        target = plan.topic_id_by_pack[place.pack]
        if place.concept_id is None:
            card = place.new_card or {}
            concept = Concept(
                user_id=plan.curator_id, term=card["term"], description=card["meaning"],
                example_sentence=card["example"], word_type=card["type"], cefr=band,
                created_at=now, updated_at=now,
            )
            session.add(concept)
            session.flush()
        else:
            concept = session.get(Concept, place.concept_id)
            if concept.cefr != band:
                concept.cefr = band
                concept.updated_at = now
                session.add(concept)
        kept: Optional[ConceptTopic] = None
        for link in session.exec(select(ConceptTopic).where(ConceptTopic.concept_id == concept.id)).all():
            if int(link.topic_id) == target:
                kept = link
            elif int(link.topic_id) in pack_topic_ids:
                session.delete(link)
        link = kept or ConceptTopic(concept_id=concept.id, topic_id=target)
        link.position = place.position
        link.group_name = place.group
        session.add(link)
    session.flush()


def _read(name: str) -> list[dict[str, str]]:
    with open(HERE / name, newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f, delimiter="\t"))


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--apply", action="store_true", help="commit (default: dry run)")
    args = parser.parse_args()

    from app.core.database import engine

    new_cards = {row["term"]: row for row in _read("new_cards.tsv")}
    with Session(engine) as session:
        plan = plan_changes(
            session, _read("order.tsv"), _read("deletes.tsv"), new_cards, edits=_read("edits.tsv")
        )
        print("\n".join(plan.lines))
        print("pack sizes: " + ", ".join(f"{pack} {size}" for pack, size in plan.pack_sizes.items()))
        if plan.errors:
            print(f"\n{len(plan.errors)} ERRORS, nothing can be applied:")
            print("\n".join(f"  {error}" for error in plan.errors))
            raise SystemExit(1)
        if not args.apply:
            print("DRY RUN: nothing changed")
            return
        apply_plan(session, plan)
        session.commit()
        print("APPLIED")


if __name__ == "__main__":
    main()
