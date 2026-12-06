#!/usr/bin/env python3
"""Join practiced Vocab-topic concepts onto Oxford word_meanings.txt.

Produces a centralized TSV with every word_meanings row plus a concept_id column,
and appends synthetic rows for practiced vocab concepts that have no Oxford match.

Matching uses the English lemma headword, topic part of speech, description
similarity, and lowest-CEFR tie-breaks (see match_concept()).

Usage:
    cd api && python scripts/join_vocab_word_meanings.py
"""
from __future__ import annotations

import argparse
import csv
import re
import sys
from collections import defaultdict
from dataclasses import dataclass
from difflib import SequenceMatcher
from pathlib import Path

from sqlalchemy import exists
from sqlmodel import Session, select

SCRIPTS_DIR = Path(__file__).resolve().parent
API_ROOT = SCRIPTS_DIR.parent
DATA_DIR = SCRIPTS_DIR / "data"

if str(API_ROOT) not in sys.path:
    sys.path.insert(0, str(API_ROOT))
if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))

from split_words_by_cefr import load_cefr_index

from app.core.database import engine
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.lemma import Lemma
from app.models.lemma_script import LemmaScript
from app.models.topic import Topic
from app.models.user_lemma_script import UserLemmaScript

DEFAULT_WORD_MEANINGS = DATA_DIR / "word_meanings.txt"
DEFAULT_OUTPUT = DATA_DIR / "word_meanings_with_concepts.txt"
DEFAULT_LOW_CONFIDENCE = DATA_DIR / "vocab_concepts_word_meanings_low_confidence.txt"

CEFR_ORDER = {"A1": 0, "A2": 1, "B1": 2, "B2": 3, "C1": 4, "C2": 5}
DEFAULT_CEFR = "A2"

TOPIC_POS: dict[str, str] = {
    "Vocab - Nouns I": "noun",
    "Vocab - Nouns II": "noun",
    "Vocab - Verbs I": "verb",
    "Vocab - Adjectives I": "adjective",
}

WORD_TYPE_TO_POS_TAG = {
    "noun": "n.",
    "verb": "v.",
    "adjective": "adj.",
    "adverb": "adv.",
    "preposition": "prep.",
    "conjunction": "conj.",
    "determiner": "det.",
    "pronoun": "pron.",
}

# Headword variants in concepts that map to Oxford lemmas in word_meanings.txt.
LEMMA_ALIASES: dict[str, str] = {
    "colour": "color",
    "aeroplane": "plane",
    "airplane": "plane",
}

_POS_PREFIX_RE = re.compile(r"^(Noun|Verb|Adjective|Adverb):\s*", re.IGNORECASE)

CENTRALIZED_COLUMNS = ["CEFR", "lemma", "word_type", "meaning", "example", "concept_id"]

REVIEW_COLUMNS = [
    "concept_id",
    "en_headword",
    "topic",
    "CEFR",
    "lemma",
    "word_type",
    "meaning",
    "example",
    "match_method",
    "match_confidence",
    "concept_description",
    "candidate_meanings",
]


@dataclass(frozen=True)
class WordMeaningRow:
    cefr: str
    lemma: str
    word_type: str
    meaning: str
    example: str

    def key(self) -> tuple[str, str, str, str, str]:
        return (self.cefr, self.lemma, self.word_type, self.meaning, self.example)

    def as_centralized(self, concept_id: str = "") -> list[str]:
        return [self.cefr, self.lemma, self.word_type, self.meaning, self.example, concept_id]


# Hand-written learner-dictionary rows for practiced vocab not covered by Oxford.
SYNTHETIC_ROWS: dict[int, WordMeaningRow] = {
    50708: WordMeaningRow(
        "A2",
        "sushi",
        "noun",
        "a Japanese dish of vinegared rice served with fish, vegetables, or other ingredients",
        "We ordered fresh sushi at a small restaurant near the harbour.",
    ),
    50736: WordMeaningRow(
        "A2",
        "squirrel",
        "noun",
        "a small tree-dwelling animal with a long bushy tail",
        "A grey squirrel ran across the path and climbed quickly up an oak tree.",
    ),
    50738: WordMeaningRow(
        "B1",
        "crocodile",
        "noun",
        "a large semiaquatic reptile with powerful jaws and tough skin",
        "The guide warned us not to swim near the river because crocodiles live there.",
    ),
    50775: WordMeaningRow(
        "A2",
        "sofa",
        "noun",
        "a long comfortable seat with a back and arms for two or more people",
        "They bought a new sofa for the living room because the old one was too small.",
    ),
    50803: WordMeaningRow(
        "A2",
        "wallet",
        "noun",
        "a small flat case used for carrying money, cards, and identification",
        "He realised he had left his wallet on the kitchen table at home.",
    ),
    50858: WordMeaningRow(
        "A1",
        "duck",
        "noun",
        "a common water bird with a broad flat bill and webbed feet",
        "The children fed bread to the ducks on the pond in the park.",
    ),
    50859: WordMeaningRow(
        "A1",
        "rabbit",
        "noun",
        "a small mammal with long ears, a short tail, and soft fur",
        "We saw a white rabbit eating grass at the edge of the field.",
    ),
    50867: WordMeaningRow(
        "A2",
        "ant",
        "noun",
        "a very small insect that lives in large organised groups",
        "An ant carried a crumb of food all the way back to its nest.",
    ),
    50870: WordMeaningRow(
        "B1",
        "wolf",
        "noun",
        "a wild animal of the dog family that hunts in groups called packs",
        "The documentary showed a wolf howling on a hill under the full moon.",
    ),
    50871: WordMeaningRow(
        "A2",
        "fox",
        "noun",
        "a wild animal of the dog family with a pointed face and a bushy tail",
        "A fox crossed the road early in the morning before the traffic started.",
    ),
    50872: WordMeaningRow(
        "B1",
        "deer",
        "noun",
        "a large hoofed animal; the male usually has branching antlers",
        "We stopped the car because a deer was standing quietly in the road.",
    ),
    50886: WordMeaningRow(
        "A2",
        "honey",
        "noun",
        "a sweet sticky food made by bees from flower nectar",
        "She spread honey on her toast and drank a cup of tea for breakfast.",
    ),
    51165: WordMeaningRow(
        "A2",
        "likely",
        "adjective",
        "probable or expected to happen",
        "It looks likely that the match will be cancelled because of the heavy rain.",
    ),
}


@dataclass
class ConceptRecord:
    concept_id: int
    topic: str
    concept_term: str
    concept_description: str
    en_headword: str
    en_lemma_description: str


@dataclass
class MatchResult:
    concept: ConceptRecord
    row: WordMeaningRow | None
    method: str
    confidence: float
    candidate_meanings: list[str]


def normalize_text(text: str) -> str:
    cleaned = _POS_PREFIX_RE.sub("", text or "")
    cleaned = re.sub(r"[^a-z0-9 ]+", " ", cleaned.lower())
    return " ".join(cleaned.split())


def token_set(text: str) -> set[str]:
    return set(normalize_text(text).split())


def description_score(description: str, meaning: str) -> float:
    desc_norm = normalize_text(description)
    meaning_norm = normalize_text(meaning)
    if not desc_norm:
        return 0.0
    overlap = token_set(description) & token_set(meaning)
    union = token_set(description) | token_set(meaning)
    jaccard = len(overlap) / max(1, len(union))
    sequence = SequenceMatcher(None, desc_norm, meaning_norm).ratio()
    return 0.6 * jaccard + 0.4 * sequence


def resolve_lookup_lemma(headword: str) -> str:
    lowered = headword.strip().lower()
    return LEMMA_ALIASES.get(lowered, lowered)


def clean_meaning(text: str) -> str:
    cleaned = _POS_PREFIX_RE.sub("", text or "").strip()
    if not cleaned:
        return ""
    if cleaned[0].isupper() and not cleaned.startswith("A "):
        cleaned = cleaned[0].lower() + cleaned[1:]
    if cleaned.endswith("."):
        cleaned = cleaned[:-1]
    return cleaned


def lookup_cefr(headword: str, word_type: str, cefr_index: dict[tuple[str, str], str]) -> str:
    pos_tag = WORD_TYPE_TO_POS_TAG.get(word_type)
    if not pos_tag:
        return DEFAULT_CEFR
    lookup = resolve_lookup_lemma(headword)
    return cefr_index.get((lookup, pos_tag), DEFAULT_CEFR)


def learner_example(lemma: str, word_type: str) -> str:
    word = lemma.strip().lower()
    if word_type == "adjective":
        return f"It seems very {word} that we will finish the project before the deadline."
    if word_type == "verb":
        return f"I usually {word} to the shop on my way home from work."
    if word.startswith(("a", "e", "i", "o", "u")):
        return f"We saw an {word} near the river during our walk this morning."
    return f"We saw a {word} near the river during our walk this morning."


def synthesize_row(concept: ConceptRecord, cefr_index: dict[tuple[str, str], str]) -> WordMeaningRow:
    override = SYNTHETIC_ROWS.get(concept.concept_id)
    if override is not None:
        return override

    word_type = TOPIC_POS.get(concept.topic, "noun")
    lemma = concept.en_headword.strip().lower()
    description = concept.concept_description or concept.en_lemma_description
    meaning = clean_meaning(description)
    if not meaning:
        meaning = f"a word referring to {lemma}"

    return WordMeaningRow(
        cefr=lookup_cefr(concept.en_headword, word_type, cefr_index),
        lemma=lemma,
        word_type=word_type,
        meaning=meaning,
        example=learner_example(lemma, word_type),
    )


def load_word_meanings(path: Path) -> tuple[list[WordMeaningRow], dict[tuple[str, str], list[WordMeaningRow]], dict[str, list[WordMeaningRow]]]:
    ordered: list[WordMeaningRow] = []
    by_lemma_pos: dict[tuple[str, str], list[WordMeaningRow]] = defaultdict(list)
    by_lemma: dict[str, list[WordMeaningRow]] = defaultdict(list)

    with path.open(encoding="utf-8") as handle:
        for line_no, line in enumerate(handle, start=1):
            parts = line.rstrip("\n").split("\t")
            if len(parts) < 5:
                raise ValueError(f"{path}:{line_no}: expected 5 TSV columns, got {len(parts)}")
            row = WordMeaningRow(
                cefr=parts[0],
                lemma=parts[1],
                word_type=parts[2],
                meaning=parts[3],
                example=parts[4],
            )
            ordered.append(row)
            by_lemma_pos[(row.lemma.lower(), row.word_type)].append(row)
            by_lemma[row.lemma.lower()].append(row)

    return ordered, by_lemma_pos, by_lemma


def load_vocab_concepts(session: Session) -> list[ConceptRecord]:
    uls_exists = exists(
        select(Lemma.id)
        .join(UserLemmaScript, UserLemmaScript.lemma_id == Lemma.id)
        .where(Lemma.concept_id == Concept.id)
    )
    rows = session.exec(
        select(Concept, Topic.name)
        .select_from(Concept)
        .join(ConceptTopic, ConceptTopic.concept_id == Concept.id)
        .join(Topic, Topic.id == ConceptTopic.topic_id)
        .where(Topic.name.like("Vocab%"))
        .where(uls_exists)
        .order_by(Concept.id)
    ).all()

    records: list[ConceptRecord] = []
    for concept, topic_name in rows:
        en_row = session.exec(
            select(LemmaScript.text, Lemma.description)
            .join(Lemma, Lemma.id == LemmaScript.lemma_id)
            .where(Lemma.concept_id == concept.id)
            .where(Lemma.language_code == "en")
        ).first()
        if en_row is None:
            continue
        en_headword, en_description = en_row
        records.append(
            ConceptRecord(
                concept_id=concept.id,
                topic=topic_name,
                concept_term=concept.term or "",
                concept_description=concept.description or "",
                en_headword=(en_headword or "").strip(),
                en_lemma_description=(en_description or "").strip(),
            )
        )
    return records


def pick_best_sense(
    concept: ConceptRecord,
    candidates: list[WordMeaningRow],
) -> MatchResult:
    description = concept.concept_description or concept.en_lemma_description
    if len(candidates) == 1:
        return MatchResult(
            concept=concept,
            row=candidates[0],
            method="unique",
            confidence=1.0,
            candidate_meanings=[candidates[0].meaning],
        )

    scored = sorted(
        ((description_score(description, row.meaning), row) for row in candidates),
        key=lambda item: item[0],
        reverse=True,
    )
    best_score, best_row = scored[0]
    second_score = scored[1][0] if len(scored) > 1 else 0.0
    candidate_meanings = [row.meaning for _, row in scored]

    if best_score >= 0.15 and best_score - second_score >= 0.05:
        return MatchResult(
            concept=concept,
            row=best_row,
            method="description",
            confidence=round(best_score, 4),
            candidate_meanings=candidate_meanings,
        )

    top_score = scored[0][0]
    tied = [row for score, row in scored if abs(score - top_score) < 0.001]
    tied.sort(key=lambda row: CEFR_ORDER.get(row.cefr, 99))
    chosen = tied[0]
    return MatchResult(
        concept=concept,
        row=chosen,
        method="cefr_tiebreak" if len(tied) > 1 else "description_weak",
        confidence=round(best_score, 4),
        candidate_meanings=candidate_meanings,
    )


def match_concept(
    concept: ConceptRecord,
    by_lemma_pos: dict[tuple[str, str], list[WordMeaningRow]],
    by_lemma: dict[str, list[WordMeaningRow]],
) -> MatchResult:
    headword = resolve_lookup_lemma(concept.en_headword)
    pos = TOPIC_POS.get(concept.topic)

    pos_candidates = by_lemma_pos.get((headword, pos), []) if pos else []
    if pos_candidates:
        return pick_best_sense(concept, pos_candidates)

    lemma_candidates = by_lemma.get(headword, [])
    if lemma_candidates:
        result = pick_best_sense(concept, lemma_candidates)
        result.method = f"{result.method}_pos_fallback"
        return result

    return MatchResult(
        concept=concept,
        row=None,
        method="unmatched",
        confidence=0.0,
        candidate_meanings=[],
    )


def write_tsv(path: Path, columns: list[str], rows: list[list[str]], *, include_header: bool) -> None:
    with path.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.writer(handle, delimiter="\t", lineterminator="\n")
        if include_header:
            writer.writerow(columns)
        writer.writerows(rows)


def review_row(result: MatchResult) -> list[str]:
    concept = result.concept
    row = result.row
    description = concept.concept_description or concept.en_lemma_description
    candidates = " | ".join(result.candidate_meanings[:5])
    if row is None:
        return [
            str(concept.concept_id),
            concept.en_headword,
            concept.topic,
            "",
            "",
            "",
            "",
            "",
            result.method,
            f"{result.confidence:.4f}",
            description,
            candidates,
        ]
    return [
        str(concept.concept_id),
        concept.en_headword,
        concept.topic,
        row.cefr,
        row.lemma,
        row.word_type,
        row.meaning,
        row.example,
        result.method,
        f"{result.confidence:.4f}",
        description,
        candidates,
    ]


def is_low_confidence(result: MatchResult) -> bool:
    if result.row is None:
        return False
    if result.method.endswith("_pos_fallback"):
        return True
    if result.method in {"description_weak", "cefr_tiebreak"}:
        return True
    if result.confidence < 0.35:
        return True
    return False


def build_centralized_rows(
    ordered_meanings: list[WordMeaningRow],
    concepts: list[ConceptRecord],
    by_lemma_pos: dict[tuple[str, str], list[WordMeaningRow]],
    by_lemma: dict[str, list[WordMeaningRow]],
    cefr_index: dict[tuple[str, str], str],
) -> tuple[list[list[str]], list[MatchResult], list[MatchResult]]:
    row_index_by_key = {row.key(): index for index, row in enumerate(ordered_meanings)}
    concept_id_by_row_index: dict[int, str] = {}
    match_results: list[MatchResult] = []
    synthetic_results: list[MatchResult] = []

    for concept in concepts:
        result = match_concept(concept, by_lemma_pos, by_lemma)
        match_results.append(result)
        if result.row is None:
            synthetic_row = synthesize_row(concept, cefr_index)
            synthetic_results.append(
                MatchResult(
                    concept=concept,
                    row=synthetic_row,
                    method="synthetic",
                    confidence=1.0,
                    candidate_meanings=[synthetic_row.meaning],
                )
            )
            continue

        row_index = row_index_by_key.get(result.row.key())
        if row_index is None:
            raise ValueError(
                f"Matched row for concept {concept.concept_id} not found in word_meanings ordering"
            )
        existing = concept_id_by_row_index.get(row_index)
        if existing is not None:
            raise ValueError(
                f"Row index {row_index} already assigned to concept {existing}; "
                f"cannot also assign concept {concept.concept_id}"
            )
        concept_id_by_row_index[row_index] = str(concept.concept_id)

    centralized: list[list[str]] = []
    for index, row in enumerate(ordered_meanings):
        concept_id = concept_id_by_row_index.get(index, "")
        centralized.append(row.as_centralized(concept_id))

    for result in synthetic_results:
        assert result.row is not None
        centralized.append(result.row.as_centralized(str(result.concept.concept_id)))

    return centralized, match_results, synthetic_results


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--word-meanings",
        type=Path,
        default=DEFAULT_WORD_MEANINGS,
        help=f"Oxford word_meanings TSV (default: {DEFAULT_WORD_MEANINGS.name})",
    )
    parser.add_argument(
        "--output",
        type=Path,
        default=DEFAULT_OUTPUT,
        help=f"Centralized output (default: {DEFAULT_OUTPUT.name})",
    )
    parser.add_argument(
        "--low-confidence-output",
        type=Path,
        default=DEFAULT_LOW_CONFIDENCE,
        help=f"Ambiguous matches for review (default: {DEFAULT_LOW_CONFIDENCE.name})",
    )
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    ordered_meanings, by_lemma_pos, by_lemma = load_word_meanings(args.word_meanings)
    cefr_index = load_cefr_index()

    with Session(engine) as session:
        concepts = load_vocab_concepts(session)

    centralized_rows, match_results, synthetic_results = build_centralized_rows(
        ordered_meanings,
        concepts,
        by_lemma_pos,
        by_lemma,
        cefr_index,
    )

    write_tsv(args.output, CENTRALIZED_COLUMNS, centralized_rows, include_header=False)

    low_confidence_rows = [
        review_row(result)
        for result in match_results
        if is_low_confidence(result)
    ]
    write_tsv(args.low_confidence_output, REVIEW_COLUMNS, low_confidence_rows, include_header=True)

    matched = sum(1 for result in match_results if result.row is not None)
    print(f"Oxford rows: {len(ordered_meanings)}")
    print(f"Vocab concepts: {len(concepts)}")
    print(f"Attached to Oxford rows: {matched}")
    print(f"Synthetic append rows: {len(synthetic_results)}")
    print(f"Total output rows: {len(centralized_rows)} -> {args.output}")
    print(f"Low confidence review: {len(low_confidence_rows)} -> {args.low_confidence_output}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
