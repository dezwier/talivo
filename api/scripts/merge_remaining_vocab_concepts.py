#!/usr/bin/env python3
"""Merge remaining Vocab-topic concepts onto Oxford word_meanings rows.

For concepts still in a Vocab topic without Oxford lexicon fields, find the best
matching row in word_meanings_with_concepts.txt, copy cefr/definition/example/
word_type onto the original concept id (preserving images/lemmas), link it to
the Oxford CEFR + word_type topic, and delete the duplicate concept created during
the bulk import.

Only touches concept and concept_topic.

Usage:
    cd api && python scripts/merge_remaining_vocab_concepts.py --dry-run
    cd api && python scripts/merge_remaining_vocab_concepts.py --apply
"""
from __future__ import annotations

import argparse
import csv
import re
import sys
from collections import defaultdict
from dataclasses import dataclass
from datetime import datetime, timezone
from difflib import SequenceMatcher
from pathlib import Path

from sqlalchemy import delete, func
from sqlmodel import Session, select

SCRIPTS_DIR = Path(__file__).resolve().parent
API_ROOT = SCRIPTS_DIR.parent
DATA_DIR = SCRIPTS_DIR / "data"

if str(API_ROOT) not in sys.path:
    sys.path.insert(0, str(API_ROOT))

from app.core.database import engine
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.lemma import Lemma
from app.models.lemma_script import LemmaScript
from app.models.topic import Topic
from scripts.ingest_word_meanings_with_concepts import topic_name

DEFAULT_INPUT = DATA_DIR / "word_meanings_with_concepts.txt"

TOPIC_POS: dict[str, str] = {
    "Vocab - Nouns I": "noun",
    "Vocab - Nouns II": "noun",
    "Vocab - Verbs I": "verb",
    "Vocab - Adjectives I": "adjective",
}

LEMMA_ALIASES: dict[str, str] = {
    "colour": "color",
    "aeroplane": "plane",
    "airplane": "plane",
}

_POS_PREFIX_RE = re.compile(r"^(Noun|Verb|Adjective|Adverb):\s*", re.IGNORECASE)
CEFR_ORDER = {"A1": 0, "A2": 1, "B1": 2, "B2": 3, "C1": 4, "C2": 5}


@dataclass(frozen=True)
class FileRow:
    cefr: str
    lemma: str
    word_type: str
    meaning: str
    example: str
    concept_id: int | None

    @classmethod
    def from_parts(cls, parts: list[str]) -> FileRow:
        concept_raw = parts[5].strip() if len(parts) > 5 else ""
        return cls(
            cefr=parts[0].strip(),
            lemma=parts[1].strip(),
            word_type=parts[2].strip(),
            meaning=parts[3].strip(),
            example=parts[4].strip(),
            concept_id=int(concept_raw) if concept_raw else None,
        )


@dataclass
class VocabConcept:
    concept_id: int
    vocab_topic: str
    concept_term: str
    concept_description: str
    en_headword: str
    en_lemma_description: str


@dataclass
class MergePlan:
    original: VocabConcept
    matched: FileRow
    duplicate_id: int | None
    method: str
    confidence: float


def normalize_text(text: str) -> str:
    cleaned = _POS_PREFIX_RE.sub("", text or "")
    cleaned = re.sub(r"[^a-z0-9 ]+", " ", cleaned.lower())
    return " ".join(cleaned.split())


def description_score(description: str, meaning: str) -> float:
    desc_norm = normalize_text(description)
    meaning_norm = normalize_text(meaning)
    if not desc_norm:
        return 0.0
    overlap = set(desc_norm.split()) & set(meaning_norm.split())
    union = set(desc_norm.split()) | set(meaning_norm.split())
    jaccard = len(overlap) / max(1, len(union))
    sequence = SequenceMatcher(None, desc_norm, meaning_norm).ratio()
    return 0.6 * jaccard + 0.4 * sequence


def resolve_lookup_lemma(headword: str) -> str:
    return LEMMA_ALIASES.get(headword.strip().lower(), headword.strip().lower())


def load_file_rows(path: Path) -> tuple[list[FileRow], dict[tuple[str, str], list[FileRow]], dict[str, list[FileRow]]]:
    rows: list[FileRow] = []
    by_lemma_pos: dict[tuple[str, str], list[FileRow]] = defaultdict(list)
    by_lemma: dict[str, list[FileRow]] = defaultdict(list)
    with path.open(encoding="utf-8", newline="") as handle:
        for parts in csv.reader(handle, delimiter="\t"):
            if len(parts) < 5:
                continue
            row = FileRow.from_parts(parts)
            rows.append(row)
            by_lemma_pos[(row.lemma.lower(), row.word_type)].append(row)
            by_lemma[row.lemma.lower()].append(row)
    return rows, by_lemma_pos, by_lemma


def pick_best_row(description: str, candidates: list[FileRow]) -> tuple[FileRow, str, float]:
    if len(candidates) == 1:
        return candidates[0], "unique", 1.0

    scored = sorted(
        ((description_score(description, row.meaning), row) for row in candidates),
        key=lambda item: item[0],
        reverse=True,
    )
    best_score, best_row = scored[0]
    second_score = scored[1][0] if len(scored) > 1 else 0.0
    if best_score >= 0.15 and best_score - second_score >= 0.05:
        return best_row, "description", round(best_score, 4)

    top_score = scored[0][0]
    tied = [row for score, row in scored if abs(score - top_score) < 0.001]
    tied.sort(key=lambda row: CEFR_ORDER.get(row.cefr, 99))
    return (
        tied[0],
        "cefr_tiebreak" if len(tied) > 1 else "description_weak",
        round(best_score, 4),
    )


def match_vocab_concept(
    concept: VocabConcept,
    by_lemma_pos: dict[tuple[str, str], list[FileRow]],
    by_lemma: dict[str, list[FileRow]],
) -> tuple[FileRow, str, float] | None:
    headword = resolve_lookup_lemma(concept.en_headword)
    description = concept.concept_description or concept.en_lemma_description
    pos = TOPIC_POS.get(concept.vocab_topic)

    pos_candidates = by_lemma_pos.get((headword, pos), []) if pos else []
    if pos_candidates:
        return pick_best_row(description, pos_candidates)

    lemma_candidates = by_lemma.get(headword, [])
    if lemma_candidates:
        row, method, confidence = pick_best_row(description, lemma_candidates)
        return row, f"{method}_pos_fallback", confidence
    return None


def load_remaining_vocab_concepts(session: Session) -> list[VocabConcept]:
    vocab_topic_ids = [
        topic.id
        for topic in session.exec(select(Topic).where(Topic.name.like("Vocab%"))).all()
        if topic.id is not None
    ]
    rows = session.exec(
        select(Concept, Topic.name)
        .select_from(Concept)
        .join(ConceptTopic, ConceptTopic.concept_id == Concept.id)
        .join(Topic, Topic.id == ConceptTopic.topic_id)
        .where(ConceptTopic.topic_id.in_(vocab_topic_ids))
        .where(Concept.cefr.is_(None))
        .order_by(Concept.id)
    ).all()

    concepts: list[VocabConcept] = []
    for concept, vocab_topic_name in rows:
        en_row = session.exec(
            select(LemmaScript.text, Lemma.description)
            .join(Lemma, Lemma.id == LemmaScript.lemma_id)
            .where(Lemma.concept_id == concept.id)
            .where(Lemma.language_code == "en")
        ).first()
        en_headword = (en_row[0] if en_row else concept.term) or ""
        en_description = (en_row[1] if en_row else "") or ""
        concepts.append(
            VocabConcept(
                concept_id=concept.id,
                vocab_topic=vocab_topic_name,
                concept_term=concept.term or "",
                concept_description=concept.description or "",
                en_headword=en_headword.strip(),
                en_lemma_description=en_description.strip(),
            )
        )
    return concepts


def find_duplicate_concept_id(
    session: Session,
    row: FileRow,
    *,
    keep_ids: set[int],
) -> int | None:
    matches = session.exec(
        select(Concept.id)
        .join(ConceptTopic, ConceptTopic.concept_id == Concept.id)
        .join(Topic, Topic.id == ConceptTopic.topic_id)
        .where(Concept.cefr == row.cefr)
        .where(func.lower(func.trim(Concept.term)) == row.lemma.lower())
        .where(Concept.word_type == row.word_type)
        .where(Concept.description == row.meaning)
        .where(Concept.example_sentence == row.example)
        .where(Topic.name.like("Vocab %"))
        .where(~Topic.name.like("Vocab - %"))
        .where(Concept.id.not_in(keep_ids))  # type: ignore[attr-defined]
    ).all()
    if not matches:
        return None
    if len(matches) > 1:
        return min(matches)
    return matches[0]


def build_plans(session: Session, path: Path) -> tuple[list[MergePlan], list[VocabConcept]]:
    _, by_lemma_pos, by_lemma = load_file_rows(path)
    remaining = load_remaining_vocab_concepts(session)
    keep_ids = {concept.concept_id for concept in remaining}

    plans: list[MergePlan] = []
    unmatched: list[VocabConcept] = []
    for concept in remaining:
        match = match_vocab_concept(concept, by_lemma_pos, by_lemma)
        if match is None:
            unmatched.append(concept)
            continue
        row, method, confidence = match
        duplicate_id = find_duplicate_concept_id(session, row, keep_ids=keep_ids)
        plans.append(
            MergePlan(
                original=concept,
                matched=row,
                duplicate_id=duplicate_id,
                method=method,
                confidence=confidence,
            )
        )
    return plans, unmatched


def ensure_topic(session: Session, row: FileRow) -> Topic:
    name = topic_name(row.cefr, row.word_type)
    topic = session.exec(select(Topic).where(Topic.name == name)).first()
    if topic is None:
        raise RuntimeError(f"Vocab topic not found: {name}")
    return topic


def update_word_meanings_file(path: Path, plans: list[MergePlan]) -> None:
    if not plans:
        return
    id_by_key = {
        (
            plan.matched.cefr,
            plan.matched.lemma,
            plan.matched.word_type,
            plan.matched.meaning,
            plan.matched.example,
        ): plan.original.concept_id
        for plan in plans
    }
    lines: list[str] = []
    with path.open(encoding="utf-8", newline="") as handle:
        for parts in csv.reader(handle, delimiter="\t"):
            if len(parts) < 5:
                lines.append("\t".join(parts))
                continue
            key = (parts[0], parts[1], parts[2], parts[3], parts[4])
            if key in id_by_key:
                parts = parts[:5] + [str(id_by_key[key])]
            elif len(parts) == 5:
                parts.append("")
            lines.append("\t".join(parts))
    path.write_text("\n".join(lines) + ("\n" if lines else ""), encoding="utf-8")


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--input",
        type=Path,
        default=DEFAULT_INPUT,
        help=f"Centralized TSV (default: {DEFAULT_INPUT.name})",
    )
    parser.add_argument(
        "--update-input-file",
        action="store_true",
        help="Rewrite concept_id in the TSV for merged rows",
    )
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--dry-run", action="store_true")
    group.add_argument("--apply", action="store_true")
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    input_path = args.input.resolve()
    if not input_path.is_file():
        raise SystemExit(f"Input not found: {input_path}")

    now_utc = datetime.now(timezone.utc).replace(tzinfo=None)

    with Session(engine) as session:
        plans, unmatched = build_plans(session, input_path)

        missing_duplicate = [plan for plan in plans if plan.duplicate_id is None]
        if missing_duplicate:
            sample = missing_duplicate[:5]
            raise SystemExit(
                f"{len(missing_duplicate)} merge plan(s) have no duplicate Oxford concept to remove. "
                f"Sample original ids: {[p.original.concept_id for p in sample]}"
            )

        duplicate_ids = {plan.duplicate_id for plan in plans if plan.duplicate_id is not None}
        if len(duplicate_ids) != len(plans):
            raise SystemExit("Multiple originals mapped to the same duplicate concept.")

        for duplicate_id in duplicate_ids:
            lemma_count = session.exec(
                select(func.count()).select_from(Lemma).where(Lemma.concept_id == duplicate_id)
            ).one()
            if lemma_count:
                raise SystemExit(
                    f"Duplicate concept {duplicate_id} still has {lemma_count} lemma(s); refusing to delete."
                )

        print(f"Remaining Vocab concepts: {len(plans) + len(unmatched)}")
        print(f"Matched: {len(plans)}")
        print(f"Unmatched: {len(unmatched)}")
        if unmatched:
            for concept in unmatched:
                print(
                    f"  unmatched id={concept.concept_id} headword={concept.en_headword!r} "
                    f"topic={concept.vocab_topic!r}"
                )
            raise SystemExit("Cannot merge until all remaining Vocab concepts match a file row.")

        if args.dry_run:
            for plan in plans[:8]:
                print(
                    f"  keep {plan.original.concept_id} <- delete {plan.duplicate_id} "
                    f"({plan.matched.lemma}/{plan.matched.word_type}/{plan.matched.cefr}, "
                    f"{plan.method}, {plan.confidence})"
                )
            return 0

        for plan in plans:
            original_id = plan.original.concept_id
            concept = session.get(Concept, original_id)
            if concept is None:
                raise RuntimeError(f"Concept {original_id} not found")

            row = plan.matched
            concept.term = row.lemma
            concept.description = row.meaning
            concept.cefr = row.cefr
            concept.example_sentence = row.example
            concept.word_type = row.word_type
            concept.updated_at = now_utc

            topic = ensure_topic(session, row)
            assert topic.id is not None

            session.exec(delete(ConceptTopic).where(ConceptTopic.concept_id == original_id))
            session.add(ConceptTopic(concept_id=original_id, topic_id=topic.id))

            duplicate_id = plan.duplicate_id
            assert duplicate_id is not None
            session.exec(delete(ConceptTopic).where(ConceptTopic.concept_id == duplicate_id))
            duplicate = session.get(Concept, duplicate_id)
            if duplicate is not None:
                session.delete(duplicate)

        session.commit()

    if args.update_input_file:
        update_word_meanings_file(input_path, plans)

    print(f"Merged concepts: {len(plans)}")
    print(f"Deleted duplicate concepts: {len(duplicate_ids)}")
    if args.update_input_file:
        print(f"Updated concept_id column in {input_path}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
