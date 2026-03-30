#!/usr/bin/env python3
"""
Import grammar catalog YAML files into the grammar_catalog table.

Each file assets/yaml/grammar_catalog/{code}.yaml maps to language code {code}
(rows reference languages.code).

Run from repo root or api/:
  python scripts/import_grammar_catalog.py
  python scripts/import_grammar_catalog.py --overwrite --languages it en

Options:
  --overwrite   If set, delete existing grammar_catalog rows for that language
                before import. Default: upsert+sync existing rows (by language_code+name) so
                `step` matches YAML order.
  --languages   Only import these ISO-like codes (e.g. en it). Default: all *.yaml files.
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

import yaml
from sqlalchemy import delete, func
from sqlmodel import Session, select

# Add api to path so app imports work
_API_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(_API_ROOT))

from app.core.database import engine  # noqa: E402
from app.models.grammar_catalog import GrammarCatalog  # noqa: E402
from app.models.language import Language  # noqa: E402

_DEFAULT_YAML_DIR = _API_ROOT / "assets" / "yaml" / "grammar_catalog"
_REQUIRED_ENTRY_KEYS = frozenset({"description", "example", "cefr"})


def _count_for_language(session: Session, language_code: str) -> int:
    stmt = (
        select(func.count())
        .select_from(GrammarCatalog)
        .where(GrammarCatalog.language_code == language_code)
    )
    row = session.exec(stmt).one()
    # SQLAlchemy may return either a 1-tuple row wrapper or the scalar directly.
    try:
        val = row[0]  # type: ignore[index]
    except (TypeError, KeyError):
        val = row
    return int(val)


def _parse_entries(raw: object, path: Path) -> list[tuple[int, str, str, str, str]]:
    if not isinstance(raw, dict):
        raise ValueError(f"{path}: root must be a mapping, got {type(raw).__name__}")
    # PyYAML preserves mapping insertion order; we rely on that to produce a stable
    # `step` (1..#features) for the YAML file.
    out: list[tuple[int, str, str, str, str]] = []
    for step, (name, payload) in enumerate(raw.items(), start=1):
        if not isinstance(name, str):
            raise ValueError(f"{path}: key must be str, got {type(name).__name__}")
        if not isinstance(payload, dict):
            raise ValueError(f"{path}: entry {name!r} must be a mapping")
        missing = _REQUIRED_ENTRY_KEYS - payload.keys()
        if missing:
            raise ValueError(f"{path}: entry {name!r} missing keys: {sorted(missing)}")
        desc = payload["description"]
        ex = payload["example"]
        cefr = payload["cefr"]
        if not isinstance(desc, str) or not isinstance(ex, str) or not isinstance(cefr, str):
            raise ValueError(f"{path}: entry {name!r} description/example/cefr must be strings")
        cefr_norm = cefr.strip()
        if len(cefr_norm) > 4:
            raise ValueError(f"{path}: entry {name!r} cefr longer than 4 chars: {cefr_norm!r}")
        out.append((step, name, desc, ex, cefr_norm))
    return out


def import_file(
    session: Session,
    path: Path,
    *,
    overwrite: bool,
) -> tuple[str, int]:
    """
    Returns (status_message, rows_inserted).
    status_message: 'imported' | 'synced' | 'skipped_no_language'
    """
    language_code = path.stem.lower()
    lang = session.get(Language, language_code)
    if lang is None:
        print(f"ERROR: language code {language_code!r} not in languages table (file {path.name})")
        return ("skipped_no_language", 0)

    existing = _count_for_language(session, language_code)

    text = path.read_text(encoding="utf-8")
    data = yaml.safe_load(text)
    rows = _parse_entries(data, path)

    if existing > 0 and overwrite:
        session.exec(delete(GrammarCatalog).where(GrammarCatalog.language_code == language_code))
        session.commit()

    # Insert from YAML on empty language; otherwise sync by (language_code, name).
    if existing == 0 or overwrite:
        for step, name, description, example, cefr in rows:
            session.add(
                GrammarCatalog(
                    language_code=language_code,
                    name=name,
                    step=step,
                    description=description,
                    example=example,
                    cefr=cefr,
                )
            )
        session.commit()
        print(
            f"OK {language_code}: inserted {len(rows)} row(s)"
            + (" (overwrite)" if overwrite and existing else "")
        )
        return ("imported", len(rows))

    # existing > 0 and not overwrite: update existing rows (and insert missing).
    existing_stmt = select(GrammarCatalog).where(GrammarCatalog.language_code == language_code)
    existing_rows = list(session.scalars(existing_stmt))
    existing_by_name: dict[str, GrammarCatalog] = {r.name: r for r in existing_rows if r.name is not None}

    updated = 0
    inserted = 0
    for step, name, description, example, cefr in rows:
        row = existing_by_name.get(name)
        if row is None:
            session.add(
                GrammarCatalog(
                    language_code=language_code,
                    name=name,
                    step=step,
                    description=description,
                    example=example,
                    cefr=cefr,
                )
            )
            inserted += 1
        else:
            row.step = step
            row.description = description
            row.example = example
            row.cefr = cefr
            updated += 1

    session.commit()
    print(f"OK {language_code}: synced {updated} row(s), inserted {inserted} row(s)")
    return ("synced", inserted)


def main() -> int:
    parser = argparse.ArgumentParser(description="Import grammar_catalog YAML files into the database")
    parser.add_argument(
        "--overwrite",
        action="store_true",
        help="Delete existing rows for each language before importing that file",
    )
    parser.add_argument(
        "--languages",
        nargs="*",
        default=None,
        metavar="CODE",
        help="Only import these language codes (default: all *.yaml in the catalog directory)",
    )
    args = parser.parse_args()
    if args.languages is not None and len(args.languages) == 0:
        print("ERROR: --languages requires at least one code (e.g. --languages it en)", file=sys.stderr)
        return 1
    yaml_dir = _DEFAULT_YAML_DIR.resolve()
    if not yaml_dir.is_dir():
        print(f"ERROR: not a directory: {yaml_dir}", file=sys.stderr)
        return 1

    filter_set = None
    if args.languages is not None:
        filter_set = {c.lower() for c in args.languages}

    files = sorted(yaml_dir.glob("*.yaml"))
    if not files:
        print(f"No *.yaml files in {yaml_dir}")
        return 0

    fatal_missing_language = False
    with Session(engine) as session:
        for path in files:
            code = path.stem.lower()
            if filter_set is not None and code not in filter_set:
                continue
            status, _ = import_file(session, path, overwrite=args.overwrite)
            if status == "skipped_no_language":
                fatal_missing_language = True

    return 1 if fatal_missing_language else 0


if __name__ == "__main__":
    raise SystemExit(main())
