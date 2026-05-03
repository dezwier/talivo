"""
Normalized term sets used to avoid duplicate concept lemmas across curriculum CSV batches.

See ingest_concepts_csv.py.
"""
from __future__ import annotations

import csv
from pathlib import Path

from scripts.lemma_word_description_backfill_data import CHUNK_01_EN

# 58 noun concepts added with Basic Objects expansion (A1-friendly).
CURATED_BASIC_OBJECTS_NOUNS = (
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


def normalize(text: str) -> str:
    return text.strip().lower()


def basic_objects_normalized_terms() -> set[str]:
    return {normalize(k) for k in CHUNK_01_EN} | {
        normalize(k) for k in CURATED_BASIC_OBJECTS_NOUNS
    }


DEFAULT_LESS_BASIC_CSV = Path(__file__).resolve().parent / "data" / "next_100_nouns_after_basic_objects.csv"


def load_less_basic_noun_terms_from_csv(
    path: Path | None = None,
) -> set[str]:
    """
    Normalized `noun` column from the Less Basic Objects batch CSV, if the file exists.
    """
    csv_path = path or DEFAULT_LESS_BASIC_CSV
    if not csv_path.is_file():
        return set()
    with csv_path.open(newline="", encoding="utf-8") as f:
        rows = list(csv.DictReader(f))
    out: set[str] = set()
    for row in rows:
        n = (row.get("noun") or "").strip()
        if n:
            out.add(normalize(n))
    return out


def default_ingest_exclusion_terms(
    *,
    include_less_basic_csv: bool = True,
    less_basic_csv_path: Path | None = None,
) -> set[str]:
    excl = basic_objects_normalized_terms()
    if include_less_basic_csv:
        excl |= load_less_basic_noun_terms_from_csv(less_basic_csv_path)
    return excl
