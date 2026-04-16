"""
Expand the "Basic Objects" topic deck to 100 noun concepts for user_id=1.

This script:
- uses a curated set of 58 CEFR A1-friendly noun terms,
- guarantees they do not overlap with the existing 42-word English source list,
- inserts missing `concept` rows with only required fields (`term`, `user_id`),
- links concepts to the "Basic Objects" topic via `concept_topic`,
- verifies the topic ends at exactly 100 unique normalized terms.

Usage:
    cd api && python scripts/expand_basic_objects_to_100_nouns.py
"""
from __future__ import annotations

from collections import defaultdict
from pathlib import Path
import sys

from sqlalchemy import func
from sqlmodel import Session, select

# Ensure `app` imports resolve when running as `python scripts/...`.
API_ROOT = Path(__file__).resolve().parents[1]
if str(API_ROOT) not in sys.path:
    sys.path.insert(0, str(API_ROOT))

from app.core.database import engine
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.topic import Topic
from scripts.lemma_word_description_backfill_data import CHUNK_01_EN

TARGET_TOPIC_NAME = "basic objects"
TARGET_USER_ID = 1
TARGET_TOTAL = 100

# 58 new noun concepts (A1-friendly), intentionally excluding the existing 42.
CURATED_NEW_NOUNS = (
    "tree",
    "sun",
    "cloud",
    "road",
    "park",
    "school",
    "store",
    "market",
    "farm",
    "garden",
    "city",
    "village",
    "beach",
    "island",
    "lake",
    "bridge",
    "wall",
    "floor",
    "ceiling",
    "room",
    "kitchen",
    "bathroom",
    "bedroom",
    "table",
    "bed",
    "sofa",
    "mirror",
    "lamp",
    "bag",
    "box",
    "bottle",
    "cup",
    "plate",
    "spoon",
    "fork",
    "knife",
    "pencil",
    "pen",
    "paper",
    "notebook",
    "map",
    "photo",
    "ball",
    "toy",
    "shirt",
    "shoe",
    "hat",
    "coat",
    "dress",
    "sock",
    "glove",
    "ring",
    "watch",
    "wallet",
    "ticket",
    "bus",
    "train",
    "airplane",
)


def _normalize(text: str) -> str:
    return text.strip().lower()


def _validate_curated_list() -> set[str]:
    curated_norm = [_normalize(term) for term in CURATED_NEW_NOUNS]
    if len(curated_norm) != 58:
        raise ValueError(f"Expected 58 curated words, got {len(curated_norm)}")
    if len(set(curated_norm)) != len(curated_norm):
        duplicates = sorted(
            term for term, count in defaultdict(int, ((t, curated_norm.count(t)) for t in curated_norm)).items() if count > 1
        )
        raise ValueError(f"Curated list has duplicates: {duplicates}")

    existing_42_norm = {_normalize(term) for term in CHUNK_01_EN.keys()}
    overlap = sorted(set(curated_norm) & existing_42_norm)
    if overlap:
        raise ValueError(f"Curated list overlaps existing 42 terms: {overlap}")

    return set(existing_42_norm)


def _fetch_topic(session: Session) -> Topic:
    topic = session.exec(
        select(Topic).where(func.lower(func.trim(Topic.name)) == TARGET_TOPIC_NAME)
    ).first()
    if topic is None:
        raise RuntimeError("Could not find topic named 'Basic Objects'.")
    return topic


def _topic_terms(session: Session, topic_id: int) -> list[tuple[int, str]]:
    rows = session.exec(
        select(Concept.id, Concept.term)
        .join(ConceptTopic, ConceptTopic.concept_id == Concept.id)
        .where(ConceptTopic.topic_id == topic_id)
        .order_by(func.lower(Concept.term))
    ).all()
    return list(rows)


def main() -> None:
    _ = _validate_curated_list()

    with Session(engine) as session:
        topic = _fetch_topic(session)
        current_rows = _topic_terms(session, topic.id)
        current_norm_terms = {_normalize(term) for _, term in current_rows}
        current_total = len(current_norm_terms)

        if current_total > TARGET_TOTAL:
            raise RuntimeError(
                f"Topic already has {current_total} unique terms, exceeding target {TARGET_TOTAL}."
            )

        needed = TARGET_TOTAL - current_total
        selectable = [term for term in CURATED_NEW_NOUNS if _normalize(term) not in current_norm_terms]

        if needed > len(selectable):
            raise RuntimeError(
                "Not enough available curated nouns to reach target total. "
                f"needed={needed}, available={len(selectable)}"
            )

        words_to_add = selectable[:needed]

        created_concepts = 0
        reused_concepts = 0
        linked_rows = 0

        for term in words_to_add:
            normalized = _normalize(term)

            concept_id = session.exec(
                select(Concept.id)
                .where(Concept.user_id == TARGET_USER_ID)
                .where(func.lower(func.trim(Concept.term)) == normalized)
                .order_by(Concept.id)
            ).first()

            if concept_id is None:
                concept = Concept(user_id=TARGET_USER_ID, term=term)
                session.add(concept)
                session.flush()
                concept_id = concept.id
                created_concepts += 1
            else:
                reused_concepts += 1

            existing_link = session.get(ConceptTopic, (concept_id, topic.id))
            if existing_link is None:
                session.add(ConceptTopic(concept_id=concept_id, topic_id=topic.id))
                linked_rows += 1

        session.commit()

        final_rows = _topic_terms(session, topic.id)
        final_norm_terms = {_normalize(term) for _, term in final_rows}
        final_total = len(final_norm_terms)

        if final_total != TARGET_TOTAL:
            raise RuntimeError(
                f"Verification failed: expected {TARGET_TOTAL} unique terms, got {final_total}."
            )

    print(
        "Basic Objects expansion complete: "
        f"topic_id={topic.id}, created_concepts={created_concepts}, "
        f"reused_concepts={reused_concepts}, linked_rows={linked_rows}, "
        f"added_terms={len(words_to_add)}, final_unique_terms={final_total}"
    )
    print("New terms added: " + ", ".join(words_to_add))


if __name__ == "__main__":
    main()
