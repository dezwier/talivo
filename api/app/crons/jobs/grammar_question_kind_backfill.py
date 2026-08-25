"""
One-time backfill: classify existing grammar_question rows as theory or practice.

Does not regenerate questions. Rows with kind already set are skipped unless
--overwrite. Run from the api/ directory:

  python -m app.crons.jobs.grammar_question_kind_backfill --dry-run
  python -m app.crons.jobs.grammar_question_kind_backfill
  python -m app.crons.jobs.grammar_question_kind_backfill --overwrite --max 40
"""

from __future__ import annotations

import argparse
import logging
import os
from typing import Any

os.environ.setdefault("ENVIRONMENT", "development")

from sqlmodel import Session, select

from app.core.database import engine
from app.models.grammar_question import GrammarQuestion
from app.services.grammar_catalog_service.quiz import QUIZ_KINDS
from app.services.llm_service import call_gemini_api
from app.services.platform_config import get_gemini_model

logger = logging.getLogger(__name__)

_BATCH_SIZE = 40
_MAX_OUTPUT_TOKENS = 8192
_KIND_ALIASES = {
    "theory": "theory",
    "t": "theory",
    "practice": "practice",
    "p": "practice",
}


def _payload_snippet(row: GrammarQuestion) -> dict[str, Any]:
    payload = row.payload if isinstance(row.payload, dict) else {}
    item: dict[str, Any] = {
        "id": int(row.id) if row.id is not None else 0,
        "type": str(row.type or ""),
        "prompt": str(row.prompt or ""),
        "explain": str(row.explain or "")[:240],
    }
    qtype = item["type"]
    if qtype == "mcq":
        choices = payload.get("choices") or []
        item["choices"] = [
            str(choice.get("text") or "")
            for choice in choices
            if isinstance(choice, dict)
        ][:4]
    elif qtype == "match":
        item["pairs"] = payload.get("pairs") or []
    elif qtype == "order":
        item["tokens"] = payload.get("tokens") or []
    return item


def build_classify_prompt(items: list[dict[str, Any]]) -> str:
    numbered = "\n".join(f"- {item}" for item in items)
    return f"""Classify each grammar quiz question as theory or practice.

theory: tests recall of a rule — terminology, paradigms, form↔use, when to pick X vs Y.
practice: tests applying the rule in an example — correct sentence, error spot, word order, fill a phrase.

Use only the question text (prompt, type, choices/pairs/tokens). Do not invent ids.

Questions:
{numbered}

Return compact JSON with no extra whitespace or pretty-print:
{{"items":[{{"id":123,"kind":"theory"}},{{"id":124,"kind":"practice"}}]}}
"""


def parse_classifications(
    data: object, *, allowed_ids: set[int]
) -> dict[int, str]:
    if isinstance(data, list):
        raw = data
    elif isinstance(data, dict):
        raw = data.get("items")
    else:
        return {}
    if not isinstance(raw, list):
        return {}
    out: dict[int, str] = {}
    for item in raw:
        if not isinstance(item, dict):
            continue
        try:
            qid = int(item.get("id"))
        except (TypeError, ValueError):
            continue
        if qid not in allowed_ids or qid in out:
            continue
        kind = _KIND_ALIASES.get(str(item.get("kind") or "").strip().lower())
        if kind not in QUIZ_KINDS:
            continue
        out[qid] = kind
    return out


def _chunks(rows: list[GrammarQuestion], size: int) -> list[list[GrammarQuestion]]:
    return [rows[i : i + size] for i in range(0, len(rows), size)]


def run(
    session: Session,
    *,
    dry_run: bool = False,
    overwrite: bool = False,
    max_questions: int | None = None,
) -> dict[str, int]:
    stmt = select(GrammarQuestion).order_by(GrammarQuestion.id)
    if not overwrite:
        stmt = stmt.where(GrammarQuestion.kind.is_(None))
    rows = list(session.exec(stmt).all())
    if max_questions is not None:
        rows = rows[: max(0, max_questions)]

    stats = {
        "candidates": len(rows),
        "classified": 0,
        "skipped": 0,
        "failed_batches": 0,
    }
    if not rows:
        logger.info("Grammar question kind backfill: 0 candidates")
        return stats

    model_name = get_gemini_model()
    for batch in _chunks(rows, _BATCH_SIZE):
        items = [_payload_snippet(row) for row in batch if row.id is not None]
        allowed = {int(item["id"]) for item in items}
        prompt = build_classify_prompt(items)
        try:
            llm_data, _usage = call_gemini_api(
                prompt=prompt,
                system_instruction=None,
                model_name=model_name,
                temperature=0.0,
                max_output_tokens=_MAX_OUTPUT_TOKENS,
                response_mime_type_json=True,
                thinking_level="low",
            )
        except Exception as exc:
            stats["failed_batches"] += 1
            logger.warning("Kind classify batch failed: %s", exc)
            continue
        classified = parse_classifications(llm_data, allowed_ids=allowed)
        by_id = {int(row.id): row for row in batch if row.id is not None}
        for qid, kind in classified.items():
            row = by_id.get(qid)
            if row is None:
                continue
            stats["classified"] += 1
            if dry_run:
                continue
            row.kind = kind
            session.add(row)
        missing = allowed - set(classified)
        stats["skipped"] += len(missing)
        if not dry_run:
            session.commit()

    logger.info(
        "Grammar question kind backfill%s: candidates=%s classified=%s skipped=%s failed_batches=%s",
        " (dry run)" if dry_run else "",
        stats["candidates"],
        stats["classified"],
        stats["skipped"],
        stats["failed_batches"],
    )
    return stats


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Classify existing grammar_question rows as theory or practice",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Classify without writing kind values",
    )
    parser.add_argument(
        "--overwrite",
        action="store_true",
        help="Reclassify rows that already have a kind",
    )
    parser.add_argument(
        "--max",
        dest="max_questions",
        type=int,
        default=None,
        metavar="N",
        help="Classify at most N questions this run",
    )
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    with Session(engine) as session:
        run(
            session,
            dry_run=args.dry_run,
            overwrite=args.overwrite,
            max_questions=args.max_questions,
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
