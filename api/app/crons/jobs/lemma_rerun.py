"""
Rerun lemmas with the current text model: ``lemma_prefill --rerun`` (runner param ``rerun: true``).

Candidates: lemmas with AI content (at least one ``lemma_version``) and no version of the
current text model (``OPENAI_MODEL``). Each gets that model's version only
(``run_batch_lemma_generation_sync(version_of_lemma_id=...)``): canonical rows, lemma ids,
user progress, audio and grammar breakdowns stay as they are; older versions stay as the
fallback. Users on "newest" see the new version once the admin's ``ai_text_models`` list has
the model on top.

Priority: lemmas with the most learners (distinct users with progress) first, then lemma id.
Filters: ``--languages`` (lemma language) and ``--topics`` (concepts on those topics).
"""
from __future__ import annotations

import logging
import sys
import time
from typing import Any, Callable

from sqlalchemy import exists, func, select
from sqlmodel import Session

from app.core.config import settings
from app.core.database import engine
from app.crons.lib import db_target_line
from app.crons.prefill_controls import PrefillRunContext
from app.crons.summary import set_run_summary
from app.crons.topic_filter import resolve_topic_filter
from app.models.models import (
    Concept,
    ConceptTopic,
    Lemma,
    LemmaVersion,
    UserLemmaScript,
)
from app.services.ai_model_service import current_model
from app.services.lemma_service.generation import run_batch_lemma_generation_sync
from app.services.lemma_service.generation_usage import (
    LemmaGenerationRunStats,
    print_lemma_generation_run_report,
)

logger = logging.getLogger(__name__)
GENERATION_ATTEMPTS = 2


def rerun_candidates(
    session: Session,
    model: str,
    *,
    language_filter: set[str] | None = None,
    topic_filter: set[int] | None = None,
) -> list[tuple[int, int, str]]:
    """(lemma_id, concept_id, language_code) lacking ``model``'s version, busiest first."""
    learners = (
        select(UserLemmaScript.lemma_id, func.count(func.distinct(UserLemmaScript.user_id)).label("n"))
        .group_by(UserLemmaScript.lemma_id)
        .subquery()
    )
    stmt = (
        select(Lemma.id, Lemma.concept_id, Lemma.language_code)
        .outerjoin(learners, learners.c.lemma_id == Lemma.id)
        .where(exists().where(LemmaVersion.lemma_id == Lemma.id))
        .where(~exists().where(LemmaVersion.lemma_id == Lemma.id, LemmaVersion.model == model))
        .order_by(func.coalesce(learners.c.n, 0).desc(), Lemma.id.asc())
    )
    if language_filter:
        stmt = stmt.where(func.lower(Lemma.language_code).in_(sorted(language_filter)))
    if topic_filter:
        stmt = stmt.where(
            Lemma.concept_id.in_(
                select(ConceptTopic.concept_id).where(ConceptTopic.topic_id.in_(sorted(topic_filter)))
            )
        )
    return [(int(a), int(b), str(c).lower()) for a, b, c in session.exec(stmt).all()]


def run_rerun(
    session: Session,
    *,
    max_items: int,
    language_filter: set[str] | None,
    topic_filter: set[int] | None,
    dry_run: bool,
    cost_stats: LemmaGenerationRunStats | None = None,
    run_context: PrefillRunContext | None = None,
) -> dict[str, Any]:
    ctx = run_context or PrefillRunContext()
    model = current_model("text")
    candidates = rerun_candidates(
        session, model, language_filter=language_filter, topic_filter=topic_filter
    )
    session.rollback()
    ctx.print("=== lemma_prefill --rerun: start overview ===")
    ctx.print(db_target_line(settings.database_url))
    ctx.print(f"Lemma model: {model} | lemmas without its version: {len(candidates)}")
    stats: dict[str, Any] = {"candidates": len(candidates), "filled": 0, "errors": 0, "listed": 0}
    for lemma_id, concept_id, language_code in candidates:
        if ctx.cancelled():
            stats["cancelled"] = True
            break
        if stats["filled"] >= max_items or stats["errors"] >= max_items or stats["listed"] >= max_items:
            break
        concept = session.get(Concept, concept_id)
        term = ((concept.term if concept else "") or "").strip() or "(empty concept term)"
        description, attribution = (concept.description, concept.attribution) if concept else (None, None)
        session.rollback()  # no open transaction across the LLM call
        if dry_run:
            ctx.print(f'[dry-run] lemma {lemma_id} "{term}" -> {language_code}')
            stats["listed"] += 1
            continue
        generated = 0
        for attempt in range(1, GENERATION_ATTEMPTS + 1):
            try:
                response = run_batch_lemma_generation_sync(
                    term=term,
                    target_language_codes=[language_code],
                    description=description,
                    attribution=attribution,
                    concept_id=concept_id,
                    notify_card_ready=False,
                    generate_audio=False,
                    schedule_grammar_breakdown_prefill_enabled=False,
                    version_of_lemma_id=lemma_id,
                )
            except Exception as e:  # keep the batch going
                logger.warning("lemma rerun failed lemma_id=%s: %s", lemma_id, e)
                continue
            if cost_stats is not None and response.total_token_usage:
                cost_stats.add_batch_total_usage(response.total_token_usage)
            generated = len(response.lemmas or [])
            if generated:
                break
            time.sleep(attempt)
        if generated:
            stats["filled"] += 1
            if cost_stats is not None:
                cost_stats.lemmas_generated += generated
            ctx.print(f'lemma {lemma_id} "{term}" -> {language_code} | OK')
        else:
            stats["errors"] += 1
            print(f'lemma {lemma_id} "{term}" -> {language_code} | ERROR: no version made',
                  file=sys.stderr, flush=True)
    set_run_summary(f"rerun {model}: filled={stats['filled']} failed={stats['errors']}")
    return stats


def run_rerun_job(
    *,
    max_items: int = 100,
    languages: list[str] | None = None,
    topics: list[str | int] | None = None,
    dry_run: bool = False,
    should_cancel: Callable[[], bool] | None = None,
    log_line: Callable[[str], None] | None = None,
) -> int:
    """Called by ``lemma_prefill.run_prefill_job(rerun=True)`` (it checks the LLM config)."""
    topic_filter: set[int] | None = None
    if topics:
        try:
            with Session(engine) as session:
                topic_filter = resolve_topic_filter(session, topics)
        except ValueError as e:
            print(f"ERROR: {e}", file=sys.stderr)
            return 1
    cost_stats = LemmaGenerationRunStats()
    try:
        with Session(engine) as session:
            stats = run_rerun(
                session,
                max_items=max(1, max_items),
                language_filter={c.lower() for c in languages} if languages else None,
                topic_filter=topic_filter,
                dry_run=dry_run,
                cost_stats=None if dry_run else cost_stats,
                run_context=PrefillRunContext(should_cancel=should_cancel, log_line=log_line),
            )
        print(f"=== lemma_prefill --rerun: done {stats} ===", flush=True)
        return 0
    except KeyboardInterrupt:
        cost_stats.interrupted = True
        return 130
    except Exception:
        logger.exception("lemma_prefill --rerun failed")
        return 1
    finally:
        if not dry_run:
            print_lemma_generation_run_report(cost_stats, title="lemma_prefill --rerun")
