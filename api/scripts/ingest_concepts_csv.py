"""
Insert concept rows from a CSV and optionally attach them to a topic deck.

CSV columns are configurable (see --term-column / --description-column). Typical batches:
  - Verbs: word, description
  - Nouns: noun, description

Excludes normalized terms already used in Basic Objects, curated expansion nouns, the
Less Basic Objects CSV (scripts/data/next_100_nouns_after_basic_objects.csv when present),
and optionally live DB concepts linked to topic "Basic Objects".

Usage:
    cd api && python scripts/ingest_concepts_csv.py \\
      --csv scripts/data/basic_verbs_100.csv --term-column word \\
      --topic-name "Basic Verbs" --user-id 7 --dry-run

    cd api && python scripts/ingest_concepts_csv.py --csv ... --topic-name "Basic Verbs" --apply
"""
from __future__ import annotations

import argparse
import csv
import sys
from datetime import datetime, timezone
from pathlib import Path

from sqlalchemy import func
from sqlmodel import Session, select

API_ROOT = Path(__file__).resolve().parents[1]
if str(API_ROOT) not in sys.path:
    sys.path.insert(0, str(API_ROOT))

from scripts.curriculum_exclusion_terms import default_ingest_exclusion_terms

from app.core.database import engine
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.enums import TopicShareStatus, TopicVisibility
from app.models.topic import Topic
from app.models.user_topic import UserTopic

TARGET_TOPIC_BASIC_OBJECTS = "basic objects"


def normalize(text: str) -> str:
    return text.strip().lower()


def merge_live_basic_objects_terms(session: Session, exclusions: set[str]) -> None:
    topic = session.exec(
        select(Topic).where(func.lower(func.trim(Topic.name)) == TARGET_TOPIC_BASIC_OBJECTS)
    ).first()
    if topic is None:
        print("Note: no topic named 'Basic Objects' found; skipping DB merge.")
        return
    rows = session.exec(
        select(Concept.term)
        .join(ConceptTopic, ConceptTopic.concept_id == Concept.id)
        .where(ConceptTopic.topic_id == topic.id)
    ).all()
    before = len(exclusions)
    exclusions.update(normalize(t) for t in rows)
    print(
        f"Merged {len(exclusions) - before} term(s) from live topic Basic Objects "
        f"(topic_id={topic.id})."
    )


def find_topic_owned_by_user(session: Session, *, user_id: int, topic_name_lower: str) -> Topic | None:
    return session.exec(
        select(Topic)
        .join(UserTopic, UserTopic.topic_id == Topic.id)
        .where(UserTopic.user_id == user_id)
        .where(UserTopic.owner == True)  # noqa: E712
        .where(func.lower(func.trim(Topic.name)) == topic_name_lower)
    ).first()


def reference_topic_visibility(session: Session) -> TopicVisibility:
    ref = session.exec(
        select(Topic).where(func.lower(func.trim(Topic.name)) == TARGET_TOPIC_BASIC_OBJECTS)
    ).first()
    if ref is not None:
        return ref.visibility
    return TopicVisibility.PUBLIC


def get_or_create_owned_topic(
    session: Session,
    *,
    user_id: int,
    topic_name: str,
    dry_run: bool,
) -> tuple[Topic | None, bool]:
    """Returns (topic, created). If dry_run and topic would be created, returns (None, True)."""
    key = normalize(topic_name)
    existing = find_topic_owned_by_user(session, user_id=user_id, topic_name_lower=key)
    if existing is not None:
        return existing, False

    if dry_run:
        return None, True

    vis = reference_topic_visibility(session)
    topic = Topic(
        name=topic_name.strip(),
        description=None,
        icon=None,
        visibility=vis,
    )
    session.add(topic)
    session.flush()
    session.add(
        UserTopic(
            user_id=user_id,
            topic_id=topic.id,
            owner=True,
            liked=False,
            subscribed=False,
            shared=False,
            share_status=TopicShareStatus.NONE.value,
        )
    )
    session.flush()
    return topic, True


def parse_args() -> argparse.Namespace:
    p = argparse.ArgumentParser(description="Ingest concepts from CSV; optional topic linking.")
    p.add_argument("--csv", type=Path, required=True, help="Path to CSV file")
    p.add_argument("--term-column", default="word", help="Column for lemma/term (default: word)")
    p.add_argument(
        "--description-column",
        default="description",
        help="Column for description (default: description)",
    )
    p.add_argument("--user-id", type=int, default=7, help="concept.user_id (default: 7)")
    p.add_argument(
        "--topic-name",
        default=None,
        help="If set, create or reuse this owned topic and link all CSV concepts to it",
    )
    g = p.add_mutually_exclusive_group(required=True)
    g.add_argument("--dry-run", action="store_true", help="Print actions without committing")
    g.add_argument("--apply", action="store_true", help="Insert rows and optional topic links")
    p.add_argument(
        "--merge-db-topic-basic-objects",
        "--merge-topic-basic-objects",
        dest="merge_db_basic_objects",
        action="store_true",
        help="Also exclude normalized terms from concepts linked to topic Basic Objects in DB",
    )
    return p.parse_args()


def main() -> None:
    args = parse_args()
    csv_path = args.csv.resolve()
    if not csv_path.is_file():
        raise SystemExit(f"CSV not found: {csv_path}")

    exclusions = default_ingest_exclusion_terms()
    if args.merge_db_basic_objects:
        with Session(engine) as session:
            merge_live_basic_objects_terms(session, exclusions)

    with csv_path.open(newline="", encoding="utf-8") as f:
        rows = list(csv.DictReader(f))

    term_col = args.term_column
    desc_col = args.description_column
    required_cols = {term_col, desc_col}
    if not rows:
        raise SystemExit("CSV has no data rows.")
    if not required_cols.issubset(set(rows[0].keys())):
        raise SystemExit(f"CSV must have columns {required_cols}; got {list(rows[0].keys())}")

    now_utc = datetime.now(timezone.utc).replace(tzinfo=None)

    norm_to_id: dict[str, int] = {}
    to_insert: list[tuple[str, str, str]] = []
    skipped_existing = 0

    with Session(engine) as session:
        for row in rows:
            term_raw = (row.get(term_col) or "").strip()
            desc_raw = (row.get(desc_col) or "").strip()
            if not term_raw:
                raise SystemExit(f"Empty term in CSV row ({term_col}).")
            n = normalize(term_raw)
            if n in exclusions:
                raise SystemExit(
                    f"Term {term_raw!r} overlaps curriculum exclusion (normalized: {n!r})."
                )
            existing_id = session.exec(
                select(Concept.id)
                .where(Concept.user_id == args.user_id)
                .where(func.lower(func.trim(Concept.term)) == n)
                .order_by(Concept.id)
            ).first()
            if existing_id is not None:
                norm_to_id[n] = existing_id
                skipped_existing += 1
                print(f"SKIP existing concept id={existing_id} term={term_raw!r}")
            else:
                to_insert.append((term_raw, desc_raw, n))

        if args.dry_run:
            print(f"Dry-run: would insert {len(to_insert)} concept(s) for user_id={args.user_id}.")
            print(f"Skipped {skipped_existing} existing duplicate(s) for this user.")
            for term_raw, desc_raw, _ in to_insert[:5]:
                d = desc_raw[:72] if desc_raw else ""
                print(f"  - {term_raw!r}: {d}...")
            if len(to_insert) > 5:
                print(f"  ... and {len(to_insert) - 5} more")

            if args.topic_name:
                topic, would_create_topic = get_or_create_owned_topic(
                    session,
                    user_id=args.user_id,
                    topic_name=args.topic_name,
                    dry_run=True,
                )
                if topic is None and would_create_topic:
                    print(
                        f"Dry-run: would create topic {args.topic_name!r} for user_id={args.user_id} "
                        f"(visibility like Basic Objects or public)."
                    )
                elif topic is not None:
                    print(f"Dry-run: would use topic id={topic.id} name={topic.name!r}")
                print(
                    f"Dry-run: would link {len(rows)} CSV row(s) to that topic after concepts exist."
                )
            return

        inserted = 0
        for term_raw, desc_raw, n in to_insert:
            concept = Concept(
                user_id=args.user_id,
                term=term_raw,
                description=desc_raw if desc_raw else None,
                attribution=None,
                created_at=now_utc,
            )
            session.add(concept)
            session.flush()
            norm_to_id[n] = concept.id
            inserted += 1

        if args.topic_name:
            topic, topic_created = get_or_create_owned_topic(
                session,
                user_id=args.user_id,
                topic_name=args.topic_name,
                dry_run=False,
            )
            assert topic is not None
            if topic_created:
                print(
                    f"Created topic id={topic.id} name={topic.name!r} "
                    f"user_id={args.user_id} (owner)."
                )

            link_added = 0
            link_skipped = 0
            missing_link = 0
            for row in rows:
                term_raw = (row.get(term_col) or "").strip()
                n = normalize(term_raw)
                cid = norm_to_id.get(n)
                if cid is None:
                    missing_link += 1
                    print(f"MISSING concept for link term={term_raw!r}")
                    continue
                if session.get(ConceptTopic, (cid, topic.id)) is not None:
                    link_skipped += 1
                    continue
                session.add(ConceptTopic(concept_id=cid, topic_id=topic.id))
                link_added += 1

            session.commit()
            print(
                f"Inserted {inserted} concept(s) for user_id={args.user_id}; "
                f"skipped {skipped_existing} existing duplicate(s)."
            )
            print(
                f"Topic id={topic.id}: added {link_added} concept_topic link(s); "
                f"{link_skipped} already linked; {missing_link} missing."
            )
        else:
            session.commit()
            print(
                f"Inserted {inserted} concept(s) for user_id={args.user_id}; "
                f"skipped {skipped_existing} existing duplicate(s)."
            )


if __name__ == "__main__":
    main()
