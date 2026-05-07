"""
Delete Japanese kana script links and related lemma progress rows.

Targets:
- language_script links for language_code='jp' with scripts hiragana/katakana
- lemma_script rows for jp lemmas using hiragana/katakana
- user_lemma_script rows for jp lemmas using hiragana/katakana

Usage:
    cd api && python scripts/delete_japanese_kana_script_links.py
    cd api && python scripts/delete_japanese_kana_script_links.py --apply
    cd api && python scripts/delete_japanese_kana_script_links.py --apply --preview-limit 200
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

from sqlmodel import Session, col, select

API_ROOT = Path(__file__).resolve().parents[1]
if str(API_ROOT) not in sys.path:
    sys.path.insert(0, str(API_ROOT))

from app.core.database import engine
from app.models.models import LanguageScript, Lemma, LemmaScript, Script, UserLemmaScript

TARGET_LANGUAGE_CODE = "jp"
TARGET_SCRIPT_CODES = ("hiragana", "katakana")


def _target_scripts(session: Session) -> dict[int, str]:
    rows = session.exec(
        select(Script.id, Script.code).where(col(Script.code).in_(TARGET_SCRIPT_CODES))
    ).all()
    return {script_id: script_code for script_id, script_code in rows}


def _select_language_script_rows(session: Session, target_script_ids: list[int]) -> list[LanguageScript]:
    stmt = select(LanguageScript).where(
        LanguageScript.language_code == TARGET_LANGUAGE_CODE,
        col(LanguageScript.script_id).in_(target_script_ids),
    )
    return list(session.exec(stmt).all())


def _select_lemma_script_rows(session: Session, target_script_ids: list[int]) -> list[LemmaScript]:
    stmt = (
        select(LemmaScript)
        .join(Lemma, LemmaScript.lemma_id == Lemma.id)
        .where(
            Lemma.language_code == TARGET_LANGUAGE_CODE,
            col(LemmaScript.script_id).in_(target_script_ids),
        )
    )
    return list(session.exec(stmt).all())


def _select_user_lemma_script_rows(
    session: Session, target_script_ids: list[int]
) -> list[UserLemmaScript]:
    stmt = (
        select(UserLemmaScript)
        .join(Lemma, UserLemmaScript.lemma_id == Lemma.id)
        .where(
            Lemma.language_code == TARGET_LANGUAGE_CODE,
            col(UserLemmaScript.script_id).in_(target_script_ids),
        )
    )
    return list(session.exec(stmt).all())


def _print_preview(
    language_rows: list[LanguageScript],
    lemma_rows: list[LemmaScript],
    user_rows: list[UserLemmaScript],
    script_code_by_id: dict[int, str],
    preview_limit: int,
) -> None:
    print("Preview of rows that match deletion criteria:\n", flush=True)

    print(f"language_script: {len(language_rows)} row(s)", flush=True)
    for row in language_rows[:preview_limit]:
        print(
            f"  - language_code={row.language_code}, script_id={row.script_id}, "
            f"script_code={script_code_by_id.get(row.script_id, 'unknown')}, "
            f"is_default={row.is_default}, learning_order={row.learning_order}",
            flush=True,
        )
    if len(language_rows) > preview_limit:
        print(f"  ... {len(language_rows) - preview_limit} more", flush=True)
    print("", flush=True)

    print(f"lemma_script: {len(lemma_rows)} row(s)", flush=True)
    for row in lemma_rows[:preview_limit]:
        text_preview = row.text[:60].replace("\n", " ")
        print(
            f"  - lemma_id={row.lemma_id}, script_id={row.script_id}, "
            f"script_code={script_code_by_id.get(row.script_id, 'unknown')}, "
            f"text='{text_preview}'",
            flush=True,
        )
    if len(lemma_rows) > preview_limit:
        print(f"  ... {len(lemma_rows) - preview_limit} more", flush=True)
    print("", flush=True)

    print(f"user_lemma_script: {len(user_rows)} row(s)", flush=True)
    for row in user_rows[:preview_limit]:
        print(
            f"  - id={row.id}, user_id={row.user_id}, lemma_id={row.lemma_id}, "
            f"script_id={row.script_id}, script_code={script_code_by_id.get(row.script_id, 'unknown')}",
            flush=True,
        )
    if len(user_rows) > preview_limit:
        print(f"  ... {len(user_rows) - preview_limit} more", flush=True)
    print("", flush=True)


def main() -> int:
    parser = argparse.ArgumentParser(
        description=(
            "Delete Japanese kana links from language_script and dependent "
            "lemma_script/user_lemma_script rows."
        )
    )
    parser.add_argument(
        "--apply",
        action="store_true",
        help="Apply deletion. Without this flag, script runs in preview mode only.",
    )
    parser.add_argument(
        "--preview-limit",
        type=int,
        default=100,
        help="Maximum rows to print per table in preview output.",
    )
    args = parser.parse_args()

    if args.preview_limit <= 0:
        raise ValueError("--preview-limit must be greater than 0")

    with Session(engine) as session:
        script_code_by_id = _target_scripts(session)
        if not script_code_by_id:
            print(
                "No target scripts found (hiragana/katakana). Nothing to delete.",
                flush=True,
            )
            return 0

        target_script_ids = sorted(script_code_by_id.keys())
        language_rows = _select_language_script_rows(session, target_script_ids)
        lemma_rows = _select_lemma_script_rows(session, target_script_ids)
        user_rows = _select_user_lemma_script_rows(session, target_script_ids)

        _print_preview(
            language_rows=language_rows,
            lemma_rows=lemma_rows,
            user_rows=user_rows,
            script_code_by_id=script_code_by_id,
            preview_limit=args.preview_limit,
        )

        if not args.apply:
            print(
                "[preview only] No rows deleted. Re-run with --apply to perform deletion.",
                flush=True,
            )
            return 0

        if not language_rows and not lemma_rows and not user_rows:
            print("No matching rows found. Nothing deleted.", flush=True)
            return 0

        for row in user_rows:
            session.delete(row)
        for row in lemma_rows:
            session.delete(row)
        for row in language_rows:
            session.delete(row)
        session.commit()

        print(
            "Deleted rows:\n"
            f"- user_lemma_script: {len(user_rows)}\n"
            f"- lemma_script: {len(lemma_rows)}\n"
            f"- language_script: {len(language_rows)}",
            flush=True,
        )

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
