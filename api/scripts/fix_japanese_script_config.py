"""
Normalize Japanese language_script rows to only kanji + latin_translit.

Also enforces:
- latin_translit: is_default=False, is_pronunciation=False, learning_order=1
- kanji: is_default=True, is_pronunciation=True, learning_order=2

Usage:
    cd api && python scripts/fix_japanese_script_config.py
    cd api && python scripts/fix_japanese_script_config.py --apply
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

from sqlmodel import Session, select

API_ROOT = Path(__file__).resolve().parents[1]
if str(API_ROOT) not in sys.path:
    sys.path.insert(0, str(API_ROOT))

from app.core.database import engine
from app.models.models import LanguageScript, Script

LANGUAGE_CODE = "jp"
ALLOWED_CODES = ("kanji", "latin_translit")
TARGET_CONFIG = {
    "latin_translit": {"is_default": False, "is_pronunciation": False, "learning_order": 1},
    "kanji": {"is_default": True, "is_pronunciation": True, "learning_order": 2},
}


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Preview or fix Japanese language_script configuration."
    )
    parser.add_argument(
        "--apply",
        action="store_true",
        help="Apply changes. Without this flag, runs in preview mode only.",
    )
    args = parser.parse_args()

    with Session(engine) as session:
        code_by_script_id = {
            script_id: code
            for script_id, code in session.exec(select(Script.id, Script.code)).all()
        }
        script_id_by_code = {code: script_id for script_id, code in code_by_script_id.items()}

        missing = [code for code in ALLOWED_CODES if code not in script_id_by_code]
        if missing:
            raise RuntimeError(f"Missing script rows: {missing}")

        jp_rows = list(
            session.exec(
                select(LanguageScript).where(LanguageScript.language_code == LANGUAGE_CODE)
            ).all()
        )
        print(f"Current jp language_script rows: {len(jp_rows)}", flush=True)
        for row in sorted(jp_rows, key=lambda r: r.learning_order):
            print(
                f"  - script_code={code_by_script_id.get(row.script_id, 'unknown')}, "
                f"is_default={row.is_default}, is_pronunciation={row.is_pronunciation}, "
                f"learning_order={row.learning_order}",
                flush=True,
            )

        to_delete = [
            row
            for row in jp_rows
            if code_by_script_id.get(row.script_id) not in ALLOWED_CODES
        ]
        print(f"\nRows to delete: {len(to_delete)}", flush=True)
        for row in to_delete:
            print(
                f"  - script_code={code_by_script_id.get(row.script_id, 'unknown')}, "
                f"script_id={row.script_id}",
                flush=True,
            )

        to_upsert: list[tuple[str, LanguageScript | None]] = []
        for script_code in ALLOWED_CODES:
            script_id = script_id_by_code[script_code]
            existing = session.get(LanguageScript, (LANGUAGE_CODE, script_id))
            to_upsert.append((script_code, existing))

        print(f"\nRows to insert/update: {len(to_upsert)}", flush=True)
        for script_code, existing in to_upsert:
            cfg = TARGET_CONFIG[script_code]
            if existing is None:
                print(f"  - insert {script_code}: {cfg}", flush=True)
            else:
                print(
                    f"  - update {script_code}: "
                    f"is_default {existing.is_default}->{cfg['is_default']}, "
                    f"is_pronunciation {existing.is_pronunciation}->{cfg['is_pronunciation']}, "
                    f"learning_order {existing.learning_order}->{cfg['learning_order']}",
                    flush=True,
                )

        if not args.apply:
            print("\n[preview only] No changes applied. Re-run with --apply.", flush=True)
            return 0

        for row in to_delete:
            session.delete(row)

        for script_code, existing in to_upsert:
            script_id = script_id_by_code[script_code]
            cfg = TARGET_CONFIG[script_code]
            if existing is None:
                session.add(
                    LanguageScript(
                        language_code=LANGUAGE_CODE,
                        script_id=script_id,
                        is_default=cfg["is_default"],
                        is_pronunciation=cfg["is_pronunciation"],
                        learning_order=cfg["learning_order"],
                    )
                )
            else:
                existing.is_default = cfg["is_default"]
                existing.is_pronunciation = cfg["is_pronunciation"]
                existing.learning_order = cfg["learning_order"]
                session.add(existing)

        session.commit()

        updated_rows = [
            row
            for row in session.exec(
                select(LanguageScript)
                .where(LanguageScript.language_code == LANGUAGE_CODE)
                .order_by(LanguageScript.learning_order)
            ).all()
            if code_by_script_id.get(row.script_id) in ALLOWED_CODES
        ]
        print("\nApplied changes. Final jp rows:", flush=True)
        for row in updated_rows:
            print(
                f"  - script_code={code_by_script_id.get(row.script_id, 'unknown')}, "
                f"is_default={row.is_default}, is_pronunciation={row.is_pronunciation}, "
                f"learning_order={row.learning_order}",
                flush=True,
            )

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
