"""Surface strings used when logging prefill work (same text path as LLM breakdown input).

Prefill calls ``grammar_breakdown_service.get_or_create_breakdown``; there are no freestanding
prompt templates in this cron.
"""

from __future__ import annotations

from sqlmodel import Session

from app.services.lemma_script_service import get_default_script_text_for_lemma


def phrase_for_log(session: Session, lemma_id: int, *, max_len: int = 200) -> str:
    raw = get_default_script_text_for_lemma(session, lemma_id)
    p = (raw or "").strip() or "(no surface text)"
    if len(p) > max_len:
        return p[: max_len - 1] + "…"
    return p
