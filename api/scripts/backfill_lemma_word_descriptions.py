"""
Backfill dictionary-style descriptions for existing word lemmas.

This script overwrites `lemma.description` for the frozen target set of word
lemmas using hardcoded, reviewed definitions (no LLM/API generation).

Usage:
    cd api
    python scripts/backfill_lemma_word_descriptions.py --validate-only
    python scripts/backfill_lemma_word_descriptions.py --apply
    python scripts/backfill_lemma_word_descriptions.py --export-current-targets
"""
from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path
import argparse
import sys
from typing import Iterable

from sqlmodel import Session, select

# Ensure `app` imports resolve when running as `python scripts/...`.
API_ROOT = Path(__file__).resolve().parents[1]
if str(API_ROOT) not in sys.path:
    sys.path.insert(0, str(API_ROOT))
SCRIPTS_DIR = Path(__file__).resolve().parent
if str(SCRIPTS_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPTS_DIR))

from app.core.database import engine
from app.models.language_script import LanguageScript
from app.models.lemma_script import LemmaScript
from app.models.models import Lemma
from lemma_word_description_backfill_data import (  # pylint: disable=wrong-import-position
    TARGET_WORD_ROWS,
    build_definition_map,
)


@dataclass(frozen=True)
class TargetRow:
    lemma_id: int
    language_code: str
    text: str

    @property
    def normalized_key(self) -> tuple[str, str]:
        return _key(self.language_code, self.text)


def _key(language_code: str, text: str) -> tuple[str, str]:
    return language_code.strip().lower(), text.strip().lower()


def _fetch_current_word_rows(session: Session) -> list[TargetRow]:
    rows = session.exec(
        select(
            Lemma.id,
            Lemma.language_code,
            LemmaScript.text,
        )
        .join(LemmaScript, LemmaScript.lemma_id == Lemma.id)
        .join(
            LanguageScript,
            (LanguageScript.language_code == Lemma.language_code)
            & (LanguageScript.script_id == LemmaScript.script_id),
        )
        .where(Lemma.entry_kind == "word")
        .where(LanguageScript.is_default == True)  # noqa: E712
        .order_by(Lemma.id)
    ).all()
    return [
        TargetRow(
            lemma_id=int(lemma_id),
            language_code=str(language_code),
            text=str(text),
        )
        for lemma_id, language_code, text in rows
    ]


def _export_current_targets(rows: Iterable[TargetRow]) -> None:
    print("TARGET_WORD_ROWS = (")
    for row in rows:
        escaped_text = row.text.replace("\\", "\\\\").replace('"', '\\"')
        print(f'    ({row.lemma_id}, "{row.language_code.lower()}", "{escaped_text}"),')
    print(")")


def _build_frozen_rows() -> list[TargetRow]:
    return [
        TargetRow(
            lemma_id=int(lemma_id),
            language_code=str(language_code),
            text=str(text),
        )
        for lemma_id, language_code, text in TARGET_WORD_ROWS
    ]


def _validate_frozen_target_set(db_rows: list[TargetRow], frozen_rows: list[TargetRow]) -> None:
    db_set = {(row.lemma_id, row.language_code.lower(), row.text.strip()) for row in db_rows}
    frozen_set = {(row.lemma_id, row.language_code.lower(), row.text.strip()) for row in frozen_rows}

    missing_in_db = sorted(frozen_set - db_set)
    extra_in_db = sorted(db_set - frozen_set)

    if missing_in_db or extra_in_db:
        missing_preview = ", ".join(str(item) for item in missing_in_db[:8]) or "none"
        extra_preview = ", ".join(str(item) for item in extra_in_db[:8]) or "none"
        raise RuntimeError(
            "Frozen target set does not match current DB word rows. "
            f"missing_in_db={missing_preview}; extra_in_db={extra_preview}"
        )


def _validate_definition_coverage(
    frozen_rows: list[TargetRow],
    definition_map: dict[tuple[str, str], str],
) -> None:
    frozen_keys = {row.normalized_key for row in frozen_rows}
    definition_keys = set(definition_map.keys())

    missing_definitions = sorted(frozen_keys - definition_keys)
    extra_definitions = sorted(definition_keys - frozen_keys)
    empty_definitions = sorted(
        key for key, value in definition_map.items() if not isinstance(value, str) or not value.strip()
    )

    if missing_definitions or extra_definitions or empty_definitions:
        missing_preview = ", ".join([f"{lang}:{text}" for lang, text in missing_definitions[:8]]) or "none"
        extra_preview = ", ".join([f"{lang}:{text}" for lang, text in extra_definitions[:8]]) or "none"
        empty_preview = ", ".join([f"{lang}:{text}" for lang, text in empty_definitions[:8]]) or "none"
        raise RuntimeError(
            "Definition map validation failed. "
            f"missing={missing_preview}; extra={extra_preview}; empty={empty_preview}"
        )


def _apply_backfill(session: Session, frozen_rows: list[TargetRow], definition_map: dict[tuple[str, str], str]) -> None:
    updated = 0
    untouched = 0

    for row in frozen_rows:
        lemma = session.get(Lemma, row.lemma_id)
        if lemma is None:
            raise RuntimeError(f"Lemma not found for id={row.lemma_id}")
        definition = definition_map[row.normalized_key].strip()
        if (lemma.description or "").strip() == definition:
            untouched += 1
            continue
        lemma.description = definition
        session.add(lemma)
        updated += 1

    session.commit()
    print(
        "word description backfill complete: "
        f"updated={updated}, untouched={untouched}, total={len(frozen_rows)}"
    )


def main() -> None:
    parser = argparse.ArgumentParser(description="Backfill dictionary descriptions for word lemmas.")
    parser.add_argument(
        "--apply",
        action="store_true",
        help="Apply updates. Without this flag, only validation is performed.",
    )
    parser.add_argument(
        "--validate-only",
        action="store_true",
        help="Validate and exit without writing (default behavior).",
    )
    parser.add_argument(
        "--export-current-targets",
        action="store_true",
        help="Print current DB target rows as TARGET_WORD_ROWS tuple and exit.",
    )
    args = parser.parse_args()

    with Session(engine) as session:
        db_rows = _fetch_current_word_rows(session)
        if args.export_current_targets:
            _export_current_targets(db_rows)
            return

        frozen_rows = _build_frozen_rows()
        definition_map = build_definition_map()

        _validate_frozen_target_set(db_rows, frozen_rows)
        _validate_definition_coverage(frozen_rows, definition_map)
        print(
            "validation ok: "
            f"targets={len(frozen_rows)} definitions={len(definition_map)}"
        )

        if args.apply and not args.validate_only:
            _apply_backfill(session, frozen_rows, definition_map)
        else:
            print("dry run: no database updates applied")


if __name__ == "__main__":
    main()
