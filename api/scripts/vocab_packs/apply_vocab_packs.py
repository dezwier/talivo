"""Split the CEFR vocab decks into packs of 200 cards (A1.1 Vocab ... C2.1 Vocab).

Applies the December 2026 vocab review, all in one transaction:

1. Pack decks: each band deck ("A1 Vocab") becomes its first pack ("A1.1 Vocab"), keeping
   its id, followers and notifications; the other packs are new public word decks with the
   same owner. Whoever follows a band deck follows all of its packs.
2. Cards: every card in packs.tsv moves to its pack (out of every other vocab deck), its
   concept.cefr set to the pack's band; British spelling where rename_to says so.
3. New C2 cards (id "new" in packs.tsv, details in c2_new.tsv) are created in C2.1.
4. Deletes (deletes.tsv): duplicates and junk, with their lemmas, audio and user progress.

Dry run by default: prints what would change and rolls back, deleting nothing (the
deletion service removes audio and image files at once, so a dry run only counts).
--apply commits.

Run inside the API container (the data files next to this script):
    python apply_vocab_packs.py [--apply]
"""
from __future__ import annotations

import argparse
import csv
import os
import sys
from collections import Counter, defaultdict
from datetime import UTC, datetime
from pathlib import Path

sys.path.insert(0, os.getcwd())
sys.path.insert(0, "/app")

from sqlmodel import Session, select

from app.core.database import engine
from app.models.enums import TopicVisibility, TopicWordType
from app.models.models import (
    Concept,
    ConceptTopic,
    Lemma,
    Topic,
    UserLemmaScript,
    UserTopic,
)
from app.services.concept_service.cefr_topics import parse_cefr_vocab_topic_name
from app.services.concept_service.deletion import (
    delete_concept_and_associated_resources_no_commit,
)

HERE = Path(__file__).resolve().parent


def _read(name: str) -> list[dict[str, str]]:
    with open(HERE / name, newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f, delimiter="\t"))


def _pack_key(pack: str) -> tuple[str, int]:
    band, number = pack.split(".")
    return band, int(number)


def _description(band: str, number: int, total: int, groups: list[str]) -> str:
    topics = ", ".join(groups)
    return f"Learner vocabulary ({band}), pack {number} of {total}: {topics}."


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--apply", action="store_true", help="commit (default: dry run, roll back)")
    args = parser.parse_args()
    apply = args.apply

    packs = _read("packs.tsv")
    deletes = _read("deletes.tsv")
    c2_new = {row["word"]: row for row in _read("c2_new.tsv")}

    groups_by_pack: dict[str, list[str]] = defaultdict(list)
    for row in packs:
        if row["group"] not in groups_by_pack[row["pack"]]:
            groups_by_pack[row["pack"]].append(row["group"])
    packs_by_band: dict[str, list[int]] = defaultdict(list)
    for pack in groups_by_pack:
        band, number = _pack_key(pack)
        packs_by_band[band].append(number)

    report: list[str] = []
    say = report.append

    with Session(engine) as session:
        now = datetime.now(UTC).replace(tzinfo=None)
        vocab_decks = {
            int(t.id): t for t in session.exec(select(Topic)).all() if parse_cefr_vocab_topic_name(t.name)
        }
        by_name = {t.name.strip().lower(): t for t in vocab_decks.values()}

        # 1. Pack decks -------------------------------------------------------------------
        deck_by_pack: dict[str, Topic] = {}
        for band in sorted(packs_by_band):
            numbers = sorted(packs_by_band[band])
            band_deck = by_name.get(f"{band.lower()} vocab") or by_name.get(f"{band.lower()}.1 vocab")
            if band_deck is None:
                raise SystemExit(f"No deck for {band}: neither '{band} Vocab' nor '{band}.1 Vocab'")
            owners = session.exec(
                select(UserTopic).where(UserTopic.topic_id == band_deck.id, UserTopic.owner.is_(True))
            ).all()
            followers = session.exec(
                select(UserTopic).where(UserTopic.topic_id == band_deck.id, UserTopic.subscribed.is_(True))
            ).all()
            for number in numbers:
                pack = f"{band}.{number}"
                name = f"{pack} Vocab"
                description = _description(band, number, len(numbers), groups_by_pack[pack])
                deck = band_deck if number == 1 else by_name.get(name.lower())
                if deck is None:
                    deck = Topic(
                        name=name,
                        visibility=TopicVisibility.PUBLIC,
                        word_type=TopicWordType.WORDS,
                        created_at=now,
                    )
                    session.add(deck)
                    session.flush()
                    say(f"new deck      {name} (id {deck.id})")
                elif deck.name != name:
                    say(f"rename deck   {deck.name} -> {name} (id {deck.id}, {len(followers)} followers keep it)")
                deck.name = name
                deck.description = description
                session.add(deck)
                deck_by_pack[pack] = deck
                for link in list(owners) + list(followers):
                    existing = session.get(UserTopic, (link.user_id, deck.id))
                    if existing is None:
                        session.add(UserTopic(
                            user_id=link.user_id, topic_id=deck.id,
                            owner=link.owner, subscribed=link.subscribed or link.owner,
                        ))
                    elif link.subscribed and not existing.subscribed:
                        existing.subscribed = True
                        session.add(existing)
            say(f"{band}: {len(numbers)} packs, {len(followers)} followers follow all of them")
        session.flush()
        pack_deck_ids = {int(d.id) for d in deck_by_pack.values()}
        all_vocab_ids = set(vocab_decks) | pack_deck_ids

        # The curated cards' owner, for the new C2 cards.
        listed_ids = [int(r["id"]) for r in packs if r["id"].isdigit()]
        owner_counts = Counter(
            session.exec(select(Concept.user_id).where(Concept.id.in_(listed_ids))).all()  # type: ignore[attr-defined]
        )
        curator_id = owner_counts.most_common(1)[0][0]
        say(f"curated cards' owner: user {curator_id} ({owner_counts[curator_id]} of {len(listed_ids)} cards)")

        # 2. Cards into their packs --------------------------------------------------------
        concepts = {
            int(c.id): c
            for c in session.exec(select(Concept).where(Concept.id.in_(listed_ids))).all()  # type: ignore[attr-defined]
        }
        links_by_concept: dict[int, list[ConceptTopic]] = defaultdict(list)
        for link in session.exec(
            select(ConceptTopic).where(ConceptTopic.topic_id.in_(list(all_vocab_ids)))  # type: ignore[attr-defined]
        ).all():
            links_by_concept[int(link.concept_id)].append(link)

        missing, renamed, level_changed, moved = [], 0, Counter(), 0
        for row in packs:
            if not row["id"].isdigit():
                continue
            concept = concepts.get(int(row["id"]))
            if concept is None:
                missing.append(f"{row['id']} {row['word']}")
                continue
            band, _ = _pack_key(row["pack"])
            target = int(deck_by_pack[row["pack"]].id)
            if (concept.cefr or "") != band:
                level_changed[(concept.cefr or "-", band)] += 1
                concept.cefr = band
            if row["rename_to"] and concept.term != row["rename_to"]:
                concept.term = row["rename_to"]
                renamed += 1
            concept.updated_at = now
            session.add(concept)
            current = links_by_concept.get(int(concept.id), [])
            if {int(link.topic_id) for link in current} != {target}:
                moved += 1
                for link in current:
                    if int(link.topic_id) != target:
                        session.delete(link)
                if target not in {int(link.topic_id) for link in current}:
                    session.add(ConceptTopic(concept_id=concept.id, topic_id=target))
        session.flush()
        say(f"cards placed: {len(listed_ids) - len(missing)}, deck changed for {moved}, "
            f"British spelling for {renamed}")
        say("level changes: " + ", ".join(f"{a}->{b} {n}" for (a, b), n in sorted(level_changed.items())))
        if missing:
            say(f"MISSING (in packs.tsv, not in this database): {len(missing)}: " + "; ".join(missing[:30]))

        # 3. New C2 cards ------------------------------------------------------------------
        c2_deck = int(deck_by_pack["C2.1"].id)
        in_c2 = {
            (c.term or "").strip().lower()
            for c in session.exec(
                select(Concept).join(ConceptTopic, ConceptTopic.concept_id == Concept.id)
                .where(ConceptTopic.topic_id == c2_deck)
            ).all()
        }
        created = 0
        created_ids: set[int] = set()
        for row in packs:
            if row["id"] != "new" or row["word"].strip().lower() in in_c2:
                continue
            detail = c2_new[row["word"]]
            concept = Concept(
                user_id=curator_id, term=detail["word"], description=detail["meaning"],
                example_sentence=detail["example"], word_type=detail["type"], cefr="C2",
                created_at=now, updated_at=now,
            )
            session.add(concept)
            session.flush()
            session.add(ConceptTopic(concept_id=concept.id, topic_id=c2_deck))
            created_ids.add(int(concept.id))
            created += 1
        session.flush()
        say(f"new C2 cards: {created}")

        # 4. Deletes -----------------------------------------------------------------------
        delete_ids = [int(r["id"]) for r in deletes]
        found = {
            int(c.id): c
            for c in session.exec(select(Concept).where(Concept.id.in_(delete_ids))).all()  # type: ignore[attr-defined]
        }
        refused = [i for i, c in found.items() if c.user_id != curator_id]
        doomed = [i for i in delete_ids if i in found and i not in refused]
        lemma_ids = session.exec(select(Lemma.id).where(Lemma.concept_id.in_(doomed))).all() if doomed else []  # type: ignore[attr-defined]
        progress = session.exec(
            select(UserLemmaScript.user_id).where(UserLemmaScript.lemma_id.in_(list(lemma_ids)))  # type: ignore[attr-defined]
        ).all() if lemma_ids else []
        say(f"deletes: {len(doomed)} cards ({len(delete_ids) - len(found)} already gone, "
            f"{len(refused)} refused: not curated), {len(lemma_ids)} translations, "
            f"{len(progress)} progress rows of {len(set(progress))} users")
        # A listed card someone else made is only taken out of the vocab decks, never deleted.
        for concept_id in refused:
            for link in links_by_concept.get(concept_id, []):
                session.delete(link)
            say(f"unlinked only: {concept_id} {found[concept_id].term} (user {found[concept_id].user_id}'s card)")
        if apply:
            for concept_id in doomed:
                delete_concept_and_associated_resources_no_commit(session, concept_id)
        session.flush()

        # Check -----------------------------------------------------------------------------
        sizes = Counter()
        for topic_id in session.exec(
            select(ConceptTopic.topic_id).where(ConceptTopic.topic_id.in_(list(all_vocab_ids)))  # type: ignore[attr-defined]
        ).all():
            sizes[int(topic_id)] += 1
        name_of = {int(d.id): d.name for d in session.exec(select(Topic).where(Topic.id.in_(list(all_vocab_ids)))).all()}  # type: ignore[attr-defined]
        listed = set(listed_ids)
        strays = session.exec(
            select(Concept.id, Concept.term, ConceptTopic.topic_id)
            .join(ConceptTopic, ConceptTopic.concept_id == Concept.id)
            .where(ConceptTopic.topic_id.in_(list(all_vocab_ids)))  # type: ignore[attr-defined]
        ).all()
        strays = [s for s in strays if int(s[0]) not in listed and int(s[0]) not in doomed and int(s[0]) not in created_ids
                  and int(s[0]) not in refused]
        say("deck sizes: " + ", ".join(
            f"{name_of[i]} {n}" for i, n in sorted(sizes.items(), key=lambda kv: name_of[kv[0]])
        ) + ("" if apply else "  (dry run: the deleted cards still counted)"))
        if strays:
            say(f"cards in vocab decks not in packs.tsv (left where they are): {len(strays)}: "
                + "; ".join(f"{s[0]} {s[1]} ({name_of.get(int(s[2]))})" for s in strays[:30]))

        if apply:
            session.commit()
            say("APPLIED")
        else:
            session.rollback()
            say("DRY RUN: nothing changed")
    print("\n".join(report))


if __name__ == "__main__":
    main()
