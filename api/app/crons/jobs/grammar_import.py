"""
Import grammar catalog YAML files into the grammar_catalog table.

Each file assets/yaml/grammar_catalog/{native}-{learning}.yaml maps to that
native–learning pair (rows reference languages.code).

Each feature entry needs `description`, `example`, and `cefr`. `description` is
written in the native language and explains that feature of the learning language.
Current `en-*.yaml` files already use English blurbs; keep those as-is.

Run from the api/ directory:
  python -m app.crons.jobs.grammar_import
  python -m app.crons.runner --job grammar_import

Options:
  --overwrite   If set, delete existing grammar_catalog rows for that pair
                before import. Default: upsert+sync existing rows (by pair+name)
                so `step` matches YAML order.
  --pairs       Only these pair stems (e.g. en-it nl-it). Default: all *.yaml.
  --native      Only pairs with this native language code.
  --learning    Only pairs with this learning language code.
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

import yaml
from sqlmodel import Session

from app.core.database import engine
from app.services.grammar_catalog_service.catalog_upsert import upsert_catalog_for_pair
from app.services.grammar_catalog_service.pair import GrammarPair, parse_grammar_pair_stem

_API_ROOT = Path(__file__).resolve().parent.parent.parent.parent
_DEFAULT_YAML_DIR = _API_ROOT / "assets" / "yaml" / "grammar_catalog"
_REQUIRED_ENTRY_KEYS = frozenset({"description", "example", "cefr"})


def _parse_entries(raw: object, path: Path) -> list[tuple[int, str, str, str, str]]:
    if not isinstance(raw, dict):
        raise ValueError(f"{path}: root must be a mapping, got {type(raw).__name__}")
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


def _pair_from_path(path: Path) -> GrammarPair:
    try:
        return parse_grammar_pair_stem(path.stem)
    except ValueError as exc:
        raise ValueError(
            f"{path.name}: filename must be {{native}}-{{learning}}.yaml "
            f"(e.g. en-it.yaml), not a single language code"
        ) from exc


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
    try:
        pair = _pair_from_path(path)
    except ValueError as exc:
        print(f"ERROR: {exc}")
        return ("skipped_no_language", 0)

    text = path.read_text(encoding="utf-8")
    data = yaml.safe_load(text)
    rows = _parse_entries(data, path)

    try:
        status, inserted = upsert_catalog_for_pair(
            session,
            pair,
            rows,
            overwrite=overwrite,
        )
    except ValueError as exc:
        print(f"ERROR: {exc} (file {path.name})")
        return ("skipped_no_language", 0)

    if status == "imported":
        print(
            f"OK {pair.stem}: inserted {len(rows)} row(s)"
            + (" (overwrite)" if overwrite else "")
        )
    else:
        updated = len(rows) - inserted
        print(f"OK {pair.stem}: synced {updated} row(s), inserted {inserted} row(s)")
    return (status, inserted)


def _should_import(
    pair: GrammarPair,
    *,
    pair_filter: set[str] | None,
    native: str | None,
    learning: str | None,
) -> bool:
    if pair_filter is not None and pair.stem not in pair_filter:
        return False
    if native is not None and pair.native != native:
        return False
    if learning is not None and pair.learning != learning:
        return False
    return True


def run_import_job(
    *,
    overwrite: bool = False,
    pairs: list[str] | None = None,
    native: str | None = None,
    learning: str | None = None,
) -> int:
    """Run import with explicit parameters (used by app.crons.runner)."""
    if pairs is not None and len(pairs) == 0:
        print("ERROR: pairs list must be non-empty when provided", file=sys.stderr)
        return 1
    yaml_dir = _DEFAULT_YAML_DIR.resolve()
    if not yaml_dir.is_dir():
        print(f"ERROR: not a directory: {yaml_dir}", file=sys.stderr)
        return 1

    pair_filter: set[str] | None = None
    if pairs is not None:
        try:
            pair_filter = {parse_grammar_pair_stem(p).stem for p in pairs}
        except ValueError as exc:
            print(f"ERROR: {exc}", file=sys.stderr)
            return 1

    native_f = native.strip().lower() if native else None
    learning_f = learning.strip().lower() if learning else None

    files = sorted(yaml_dir.glob("*.yaml"))
    if not files:
        print(f"No *.yaml files in {yaml_dir}")
        return 0

    fatal_missing_language = False
    imported_any = False
    with Session(engine) as session:
        for path in files:
            try:
                pair = _pair_from_path(path)
            except ValueError as exc:
                print(f"ERROR: {exc}")
                fatal_missing_language = True
                continue
            if not _should_import(
                pair,
                pair_filter=pair_filter,
                native=native_f,
                learning=learning_f,
            ):
                continue
            status, _ = import_file(session, path, overwrite=overwrite)
            imported_any = True
            if status == "skipped_no_language":
                fatal_missing_language = True

    if pair_filter is not None and not imported_any and not fatal_missing_language:
        print("No matching YAML files for the requested pair filters.")

    return 1 if fatal_missing_language else 0


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Import grammar_catalog YAML files into the database"
    )
    parser.add_argument(
        "--overwrite",
        action="store_true",
        help="Delete existing rows for each pair before importing that file",
    )
    parser.add_argument(
        "--pairs",
        nargs="*",
        default=None,
        metavar="NATIVE-LEARNING",
        help="Only import these pair stems (default: all *.yaml in the catalog directory)",
    )
    parser.add_argument(
        "--native",
        default=None,
        metavar="CODE",
        help="Only import pairs with this native language code",
    )
    parser.add_argument(
        "--learning",
        default=None,
        metavar="CODE",
        help="Only import pairs with this learning language code",
    )
    args = parser.parse_args()
    if args.pairs is not None and len(args.pairs) == 0:
        print("ERROR: --pairs requires at least one stem (e.g. --pairs en-it)", file=sys.stderr)
        return 1
    return run_import_job(
        overwrite=args.overwrite,
        pairs=args.pairs,
        native=args.native,
        learning=args.learning,
    )


if __name__ == "__main__":
    raise SystemExit(main())
