"""
Service for grammatical breakdown of lemmas (word groups or feature bullets + explanations).
Uses Gemini to generate and caches results in grammar_breakdown table.
"""
import json
import logging
from typing import Any, List

from sqlalchemy.exc import IntegrityError
from sqlmodel import Session, select

from app.models.enums import LemmaEntryKind
from app.models.models import Lemma, GrammarBreakdown, Language
from app.schemas.grammar_breakdown import GrammarBreakdownItem, GrammarBreakdownResponse
from app.services.lemma_service.script import get_default_script_text_for_lemma
from app.services.prompt_service import (
    build_grammar_breakdown_user_prompt,
    LANGUAGE_CODE_TO_NAME,
)
from app.services.llm_service import call_gemini_api
from app.services.platform_config import (
    get_gemini_grammar_breakdown_model,
    get_gemini_grammar_breakdown_temperature,
)

logger = logging.getLogger(__name__)

_ALLOWED_ENTRY_KINDS = frozenset({"word", "phrase", "sentence"})
_MAX_WORD_FEATURES = 3


def lemma_entry_kind_str(raw: object) -> str:
    """Normalize DB/ORM value (Enum or plain str) for prompts, cache parsing, and prefill."""
    if isinstance(raw, LemmaEntryKind):
        return raw.value
    if isinstance(raw, str):
        s = raw.strip().lower()
        return s if s in _ALLOWED_ENTRY_KINDS else LemmaEntryKind.SENTENCE.value
    v = getattr(raw, "value", None)
    if isinstance(v, str) and v.strip().lower() in _ALLOWED_ENTRY_KINDS:
        return v.strip().lower()
    return LemmaEntryKind.SENTENCE.value


def _parse_valid_breakdown_items(
    explanation: str,
    entry_kind: str,
) -> list[dict[str, str]] | None:
    """If stored JSON matches API expectations for this lemma kind, return items; else None."""
    kind = (entry_kind or "").strip().lower()
    try:
        data = json.loads(explanation)
    except json.JSONDecodeError:
        return None
    if not isinstance(data, list) or not data:
        return None

    if kind == "word":
        out: list[dict[str, str]] = []
        for item in data:
            if not isinstance(item, dict):
                return None
            feat = item.get("feature")
            expl = item.get("explanation")
            if not isinstance(feat, str) or not isinstance(expl, str):
                return None
            feat_s, expl_s = feat.strip(), expl.strip()
            if not feat_s or not expl_s:
                return None
            out.append({"feature": feat_s, "explanation": expl_s})
        return out if out else None

    out_pg: list[dict[str, str]] = []
    for item in data:
        if not isinstance(item, dict):
            return None
        wg = item.get("word_group")
        expl = item.get("explanation")
        if not isinstance(wg, str) or not isinstance(expl, str):
            return None
        wg_s, expl_s = wg.strip(), expl.strip()
        if not wg_s or not expl_s:
            return None
        out_pg.append({"word_group": wg_s, "explanation": expl_s})
    return out_pg if out_pg else None


def stored_breakdown_explanation_is_valid(
    explanation: str,
    entry_kind: str | None = None,
) -> bool:
    """True iff stored JSON is usable for GET exists / prefill (optionally for a known lemma kind)."""
    if entry_kind is None:
        return (
            _parse_valid_breakdown_items(explanation, "sentence") is not None
            or _parse_valid_breakdown_items(explanation, "word") is not None
        )
    return _parse_valid_breakdown_items(explanation, entry_kind) is not None


def breakdown_dicts_to_api_items(items: list[dict[str, str]]) -> list[GrammarBreakdownItem]:
    """Map normalized breakdown dicts to API models (word rows use feature; phrase/sentence use word_group)."""
    out: list[GrammarBreakdownItem] = []
    for i in items:
        if "feature" in i:
            out.append(
                GrammarBreakdownItem(
                    word_group=None,
                    feature=i["feature"],
                    explanation=i["explanation"],
                )
            )
        else:
            out.append(
                GrammarBreakdownItem(
                    word_group=i["word_group"],
                    feature=None,
                    explanation=i["explanation"],
                )
            )
    return out


def delete_breakdown(
    session: Session,
    lemma_id: int,
    explanation_language_code: str,
) -> None:
    """
    Delete cached breakdown for lemma + language if it exists.
    Caller must commit. Used when refresh=true to force regeneration.
    """
    explanation_language_code = explanation_language_code.lower().strip()
    if not explanation_language_code:
        return
    stmt = select(GrammarBreakdown).where(
        GrammarBreakdown.lemma_id == lemma_id,
        GrammarBreakdown.explanation_language_code == explanation_language_code,
    )
    existing = session.exec(stmt).first()
    if existing:
        session.delete(existing)
        session.flush()


def delete_all_breakdowns_for_lemma(session: Session, lemma_id: int) -> None:
    """
    Delete all cached grammar_breakdown rows for a lemma (every explanation_language).
    Caller must commit. Used when lemma text / entry_kind changes so cache cannot stay stale.
    """
    if lemma_id <= 0:
        return
    rows = session.exec(
        select(GrammarBreakdown).where(GrammarBreakdown.lemma_id == lemma_id)
    ).all()
    for row in rows:
        session.delete(row)
    if rows:
        session.flush()


def get_existing_breakdown(
    session: Session,
    lemma_id: int,
    explanation_language_code: str,
) -> list[dict[str, str]] | None:
    """
    Return cached breakdown for lemma + language if it exists, else None.
    Does not create or count toward quota.
    """
    explanation_language_code = explanation_language_code.lower().strip()
    if not explanation_language_code:
        return None
    lemma = session.get(Lemma, lemma_id)
    if not lemma:
        return None
    entry_kind = lemma_entry_kind_str(lemma.entry_kind)

    stmt = select(GrammarBreakdown).where(
        GrammarBreakdown.lemma_id == lemma_id,
        GrammarBreakdown.explanation_language_code == explanation_language_code,
    )
    existing = session.exec(stmt).first()
    if not existing:
        return None
    return _parse_valid_breakdown_items(existing.explanation, entry_kind)


def batch_cached_breakdown_responses_for_dictionary(
    session: Session,
    lemma_ids: List[int],
    explanation_language_code: str,
) -> dict[int, GrammarBreakdownResponse]:
    """
    Load cached grammar breakdown rows for many lemmas in one query.
    Shapes match GET /grammar-breakdown/{id} for valid cache (no LLM, no quota).
    """
    lang = (explanation_language_code or "").strip().lower()
    if not lemma_ids or not lang:
        return {}
    unique_ids = list({lid for lid in lemma_ids if lid is not None})
    if not unique_ids:
        return {}
    rows = session.exec(
        select(GrammarBreakdown).where(
            GrammarBreakdown.lemma_id.in_(unique_ids),  # type: ignore[attr-defined]
            GrammarBreakdown.explanation_language_code == lang,
        )
    ).all()
    if not rows:
        return {}
    breakdown_lemma_ids = [r.lemma_id for r in rows]
    lemmas = session.exec(
        select(Lemma).where(Lemma.id.in_(breakdown_lemma_ids))  # type: ignore[attr-defined]
    ).all()
    lemma_by_id: dict[int, Lemma] = {l.id: l for l in lemmas if l.id is not None}

    concept_ids_need_native: set[int] = set()
    for row in rows:
        lem = lemma_by_id.get(row.lemma_id)
        if lem and lem.language_code.lower() != lang:
            concept_ids_need_native.add(lem.concept_id)

    native_lemma_by_concept: dict[int, Lemma] = {}
    if concept_ids_need_native:
        native_rows = session.exec(
            select(Lemma).where(
                Lemma.concept_id.in_(list(concept_ids_need_native)),  # type: ignore[attr-defined]
                Lemma.language_code == lang,
            )
        ).all()
        for nl in native_rows:
            if nl.concept_id is not None and nl.id is not None:
                native_lemma_by_concept[nl.concept_id] = nl

    out: dict[int, GrammarBreakdownResponse] = {}
    for row in rows:
        lem = lemma_by_id.get(row.lemma_id)
        if not lem:
            continue
        items_raw = _parse_valid_breakdown_items(
            row.explanation,
            lemma_entry_kind_str(lem.entry_kind),
        )
        if not items_raw:
            continue
        phrase_language_code = lem.language_code
        native_translation = None
        if lem.language_code.lower() != lang:
            nl = native_lemma_by_concept.get(lem.concept_id)
            if nl and nl.id is not None:
                native_translation = get_default_script_text_for_lemma(session, nl.id)
        out[row.lemma_id] = GrammarBreakdownResponse(
            breakdown=breakdown_dicts_to_api_items(items_raw),
            phrase_language_code=phrase_language_code,
            native_translation=native_translation,
        )
    return out


def get_or_create_breakdown(
    session: Session,
    lemma_id: int,
    explanation_language_code: str,
    *,
    captured_usage: dict[str, Any] | None = None,
    force: bool = False,
) -> list[dict[str, str]]:
    """
    Get grammatical breakdown for a lemma in the given explanation language.
    If not cached, generates via Gemini and stores the result.

    Args:
        session: DB session (caller must commit if new row is created).
        lemma_id: Lemma ID.
        explanation_language_code: Language code for explanations (e.g. user's native). Must exist in languages.

    Returns:
        List of dicts: word lemmas use keys feature + explanation; others use word_group + explanation.

    Raises:
        ValueError: Lemma not found, language not found, or LLM returned invalid data.
        Exception: Gemini API or key errors.
    """
    explanation_language_code = explanation_language_code.lower().strip()
    if not explanation_language_code:
        raise ValueError("explanation_language_code is required")

    lemma = session.get(Lemma, lemma_id)
    if not lemma:
        raise ValueError(f"Lemma with ID {lemma_id} not found")

    if lemma.language_code.lower().strip() == explanation_language_code:
        raise ValueError(
            "Lemma language and explanation language must differ: use the "
            "learning-language lemma, not a lemma in your native language."
        )

    entry_kind = lemma_entry_kind_str(lemma.entry_kind)

    # 1. Look up existing cache (kind-aware validation).
    # force regenerates even when the cache is valid, and only replaces the
    # row after Gemini returns a usable breakdown.
    stmt = select(GrammarBreakdown).where(
        GrammarBreakdown.lemma_id == lemma_id,
        GrammarBreakdown.explanation_language_code == explanation_language_code,
    )
    existing = session.exec(stmt).first()
    if existing and not force:
        parsed = _parse_valid_breakdown_items(existing.explanation, entry_kind)
        if parsed is not None:
            return parsed
        logger.warning(
            "Removing unusable grammar_breakdown id=%s for lemma_id=%s lang=%s",
            existing.id,
            lemma_id,
            explanation_language_code,
        )
        delete_breakdown(session, lemma_id, explanation_language_code)
        existing = None
    elif existing and force:
        if _parse_valid_breakdown_items(existing.explanation, entry_kind) is None:
            delete_breakdown(session, lemma_id, explanation_language_code)
            existing = None

    phrase = get_default_script_text_for_lemma(session, lemma_id)
    if not phrase or not phrase.strip():
        raise ValueError("Lemma has no term to break down")

    lang = session.get(Language, explanation_language_code)
    if not lang:
        raise ValueError(f"Explanation language '{explanation_language_code}' is not supported")

    if lemma.language_code.lower() not in LANGUAGE_CODE_TO_NAME:
        raise ValueError(f"Lemma language '{lemma.language_code}' is not supported for breakdown")

    # 3. Call Gemini (static rules first in user prompt; surface text after delimiter)
    prompt = build_grammar_breakdown_user_prompt(
        phrase.strip(),
        lemma.language_code,
        explanation_language_code,
        entry_kind,
    )
    data, token_usage = call_gemini_api(
        prompt=prompt,
        system_instruction=None,
        response_mime_type_json=True,
        model_name=get_gemini_grammar_breakdown_model(),
        temperature=get_gemini_grammar_breakdown_temperature(),
    )
    if captured_usage is not None:
        captured_usage.clear()
        captured_usage.update(token_usage)

    if not isinstance(data, list):
        raise ValueError("LLM did not return a list")

    items: list[dict[str, str]] = []
    if entry_kind == "word":
        for item in data:
            if not isinstance(item, dict):
                continue
            feat = item.get("feature")
            expl = item.get("explanation")
            if isinstance(feat, str) and isinstance(expl, str):
                fs, es = feat.strip(), expl.strip()
                if fs and es:
                    items.append({"feature": fs, "explanation": es})
        items = items[:_MAX_WORD_FEATURES]
        if not items:
            raise ValueError("LLM returned no valid feature/explanation pairs")
    else:
        for item in data:
            if not isinstance(item, dict):
                continue
            wg = item.get("word_group")
            expl = item.get("explanation")
            if isinstance(wg, str) and isinstance(expl, str):
                ws, es = wg.strip(), expl.strip()
                if ws and es:
                    items.append({"word_group": ws, "explanation": es})

        if not items:
            raise ValueError("LLM returned no valid word_group/explanation pairs")

    # 4. Store and return. Update a forced refresh in place so a failed
    # generation above never drops the previous breakdown.
    explanation_json = json.dumps(items, ensure_ascii=False)
    if existing is not None:
        existing.explanation = explanation_json
        session.add(existing)
        session.flush()
        return items
    row = GrammarBreakdown(
        lemma_id=lemma_id,
        explanation_language_code=explanation_language_code,
        explanation=explanation_json,
    )
    try:
        # Savepoint keeps caller transaction usable if concurrent writer inserted first.
        with session.begin_nested():
            session.add(row)
            session.flush()
        return items
    except IntegrityError:
        # Concurrent insert for the same (lemma_id, explanation_language_code): load canonical row.
        existing_after_race = session.exec(stmt).first()
        if existing_after_race:
            parsed = _parse_valid_breakdown_items(existing_after_race.explanation, entry_kind)
            if parsed is not None:
                logger.info(
                    "Concurrent grammar_breakdown insert detected; reusing existing row for lemma_id=%s lang=%s",
                    lemma_id,
                    explanation_language_code,
                )
                return parsed
        raise
