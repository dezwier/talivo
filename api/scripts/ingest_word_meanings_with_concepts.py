#!/usr/bin/env python3
"""Import word_meanings_with_concepts.txt into concept, topic, and concept_topic.

Adds/updates concept lexicon fields (cefr, example_sentence, word_type) and links
each row to an Oxford CEFR + word_type topic.

Rows with concept_id update that concept and replace its concept_topic links.
Rows without concept_id create a new concept and link it to the matching topic.

Only touches concept, topic, and concept_topic tables.

Usage:
    cd api && alembic upgrade head
    cd api && python scripts/ingest_word_meanings_with_concepts.py --dry-run
    cd api && python scripts/ingest_word_meanings_with_concepts.py --apply
"""
from __future__ import annotations

import argparse
import csv
import sys
from collections import defaultdict
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path

from sqlalchemy import delete
from sqlmodel import Session, select

SCRIPTS_DIR = Path(__file__).resolve().parent
API_ROOT = SCRIPTS_DIR.parent
DATA_DIR = SCRIPTS_DIR / "data"

if str(API_ROOT) not in sys.path:
    sys.path.insert(0, str(API_ROOT))

from app.core.database import engine
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicShareStatus, TopicVisibility, TopicWordType
from app.models.topic import Topic
from app.models.user_topic import UserTopic

DEFAULT_INPUT = DATA_DIR / "word_meanings_with_concepts.txt"

WORD_TYPE_TOPIC_LABELS: dict[str, str] = {
    "noun": "Nouns",
    "verb": "Verbs",
    "adjective": "Adjectives",
    "adverb": "Adverbs",
    "preposition": "Prepositions",
    "conjunction": "Conjunctions",
    "determiner": "Determiners",
    "pronoun": "Pronouns",
    "exclamation": "Exclamations",
    "number": "Numbers",
    "modal verb": "Modal Verbs",
    "auxiliary verb": "Auxiliary Verbs",
    "infinitive marker": "Infinitive Markers",
}


@dataclass(frozen=True)
class ImportRow:
    cefr: str
    lemma: str
    word_type: str
    meaning: str
    example: str
    concept_id: int | None


def topic_name(cefr: str, word_type: str) -> str:
    label = WORD_TYPE_TOPIC_LABELS.get(word_type, word_type.title())
    return f"Oxford {cefr} - {label}"


def topic_key(cefr: str, word_type: str) -> tuple[str, str]:
    return (cefr.strip().upper(), word_type.strip().lower())


def parse_input(path: Path) -> list[ImportRow]:
    rows: list[ImportRow] = []
    with path.open(encoding="utf-8", newline="") as handle:
        reader = csv.reader(handle, delimiter="\t")
        for line_no, parts in enumerate(reader, start=1):
            if not parts:
                continue
            if len(parts) < 5:
                raise ValueError(f"{path}:{line_no}: expected at least 5 columns, got {len(parts)}")
            concept_raw = parts[5].strip() if len(parts) > 5 else ""
            concept_id = int(concept_raw) if concept_raw else None
            rows.append(
                ImportRow(
                    cefr=parts[0].strip(),
                    lemma=parts[1].strip(),
                    word_type=parts[2].strip(),
                    meaning=parts[3].strip(),
                    example=parts[4].strip(),
                    concept_id=concept_id,
                )
            )
    return rows


def ensure_topic_owner(session: Session, topic: Topic, owner_user_id: int) -> None:
    assert topic.id is not None
    existing = session.exec(
        select(UserTopic).where(
            UserTopic.topic_id == topic.id,
            UserTopic.user_id == owner_user_id,
        )
    ).first()
    if existing is None:
        session.add(
            UserTopic(
                user_id=owner_user_id,
                topic_id=topic.id,
                owner=True,
                liked=False,
                subscribed=False,
                shared=False,
                share_status=TopicShareStatus.NONE.value,
            )
        )
    elif not existing.owner:
        existing.owner = True


def ensure_topics(
    session: Session,
    rows: list[ImportRow],
    *,
    dry_run: bool,
    owner_user_id: int,
) -> dict[tuple[str, str], Topic]:
    keys = {topic_key(row.cefr, row.word_type) for row in rows}
    names = {key: topic_name(key[0], key[1]) for key in keys}

    existing = session.exec(select(Topic).where(Topic.name.in_(list(names.values())))).all()
    by_name = {topic.name: topic for topic in existing}
    topics: dict[tuple[str, str], Topic] = {}

    created = 0
    for key in sorted(keys):
        name = names[key]
        topic = by_name.get(name)
        if topic is None:
            created += 1
            if dry_run:
                topics[key] = Topic(name=name)
                continue
            topic = Topic(
                name=name,
                description=f"Oxford learner vocabulary ({key[0]} {key[1]}).",
                icon=None,
                visibility=TopicVisibility.PUBLIC,
                word_type=TopicWordType.WORDS,
            )
            session.add(topic)
            session.flush()
            ensure_topic_owner(session, topic, owner_user_id)
            by_name[name] = topic
        elif not dry_run:
            ensure_topic_owner(session, topic, owner_user_id)
        topics[key] = topic

    print(f"Topics required: {len(keys)} (would create {created})")
    return topics


def load_existing_concept_ids(session: Session, concept_ids: set[int]) -> set[int]:
    if not concept_ids:
        return set()
    found = session.exec(select(Concept.id).where(Concept.id.in_(concept_ids))).all()
    return set(found)


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--input",
        type=Path,
        default=DEFAULT_INPUT,
        help=f"TSV input (default: {DEFAULT_INPUT.name})",
    )
    parser.add_argument(
        "--user-id",
        type=int,
        default=7,
        help="user_id for newly created concepts (default: 7)",
    )
    parser.add_argument(
        "--batch-size",
        type=int,
        default=500,
        help="Commit batch size for inserts/updates (default: 500)",
    )
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--dry-run", action="store_true", help="Validate and print counts only")
    group.add_argument("--apply", action="store_true", help="Write to the database")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    input_path = args.input.resolve()
    if not input_path.is_file():
        raise SystemExit(f"Input not found: {input_path}")

    rows = parse_input(input_path)
    if not rows:
        raise SystemExit("Input file has no rows.")

    update_rows = [row for row in rows if row.concept_id is not None]
    insert_rows = [row for row in rows if row.concept_id is None]
    update_ids = {row.concept_id for row in update_rows if row.concept_id is not None}

    if len(update_ids) != len(update_rows):
        raise SystemExit("Duplicate concept_id values in input file.")

    now_utc = datetime.now(timezone.utc).replace(tzinfo=None)

    with Session(engine) as session:
        topics = ensure_topics(
            session,
            rows,
            dry_run=args.dry_run,
            owner_user_id=args.user_id,
        )

        if args.dry_run:
            missing_ids = update_ids
            if update_ids:
                existing_ids = load_existing_concept_ids(session, update_ids)
                missing_ids = update_ids - existing_ids
            print(f"Rows total: {len(rows)}")
            print(f"Updates: {len(update_rows)}")
            print(f"Inserts: {len(insert_rows)}")
            if missing_ids:
                print(f"WARNING: {len(missing_ids)} concept_id values not found in DB: {sorted(missing_ids)[:10]}")
            return 0

        existing_ids = load_existing_concept_ids(session, update_ids)
        missing_ids = update_ids - existing_ids
        if missing_ids:
            raise SystemExit(
                f"{len(missing_ids)} concept_id values not found in DB: {sorted(missing_ids)[:20]}"
            )

        updated = 0
        inserted = 0
        relink_ids: list[int] = []
        pending_links: list[tuple[int, int]] = []

        for row in update_rows:
            assert row.concept_id is not None
            concept = session.get(Concept, row.concept_id)
            if concept is None:
                continue
            concept.term = row.lemma
            concept.description = row.meaning
            concept.cefr = row.cefr
            concept.example_sentence = row.example
            concept.word_type = row.word_type
            concept.updated_at = now_utc
            topic = topics[topic_key(row.cefr, row.word_type)]
            assert topic.id is not None
            relink_ids.append(row.concept_id)
            pending_links.append((row.concept_id, topic.id))
            updated += 1

        session.flush()

        for index, row in enumerate(insert_rows, start=1):
            topic = topics[topic_key(row.cefr, row.word_type)]
            concept = Concept(
                user_id=args.user_id,
                term=row.lemma,
                description=row.meaning,
                cefr=row.cefr,
                example_sentence=row.example,
                word_type=row.word_type,
                created_at=now_utc,
                updated_at=now_utc,
            )
            session.add(concept)
            session.flush()
            assert concept.id is not None
            assert topic.id is not None
            pending_links.append((concept.id, topic.id))
            inserted += 1
            if index % args.batch_size == 0:
                print(f"Inserted {index}/{len(insert_rows)} new concepts...", flush=True)

        if relink_ids:
            session.exec(delete(ConceptTopic).where(ConceptTopic.concept_id.in_(relink_ids)))  # type: ignore[arg-type]
            session.flush()

        for concept_id, topic_id in pending_links:
            session.add(ConceptTopic(concept_id=concept_id, topic_id=topic_id))

        session.commit()

        topic_counts = defaultdict(int)
        for row in rows:
            topic_counts[topic_key(row.cefr, row.word_type)] += 1

        print(f"Rows imported: {len(rows)}")
        print(f"Concepts updated: {updated}")
        print(f"Concepts inserted: {inserted}")
        print(f"concept_topic links written: {len(pending_links)}")
        print(f"Topics used: {len(topic_counts)}")
        return 0


if __name__ == "__main__":
    raise SystemExit(main())
