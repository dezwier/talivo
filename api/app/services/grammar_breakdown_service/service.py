"""
Service for grammatical breakdown of lemmas (word groups or feature bullets + explanations).
Uses the LLM to generate and caches results in grammar_breakdown table.
"""
import json
import logging
from datetime import datetime
from typing import Any, List, Optional, Sequence

from sqlalchemy.exc import IntegrityError
from sqlmodel import Session, select

from app.llm_config.versions import breakdown_version
from app.models.concept import Concept
from app.models.enums import LemmaEntryKind
from app.models.models import GrammarBreakdown, Language, Lemma
from app.schemas.grammar_breakdown import GrammarBreakdownItem, GrammarBreakdownResponse
from app.services.ai_model_service import current_model, model_order, pick_version
from app.services.generation_models import writer
from app.services.lemma_service.script import get_default_script_text_for_lemma
from app.services.lemma_service.versions import breakdown_content, versions_by_lemma
from app.services.lemma_service.word_details import VariantNote, variant_note
from app.services.llm_service import CARD_REASONING, add_usage, call_llm_json
from app.services.prompt_service import (
    LANGUAGE_CODE_TO_NAME,
    build_grammar_breakdown_user_prompt,
)

logger = logging.getLogger(__name__)

_ALLOWED_ENTRY_KINDS = frozenset({"word", "sentence"})
_MAX_WORD_FEATURES = 4
_GENERATION_ATTEMPTS = 2
# Notes are a few short lines; the cap only stops a runaway answer (reasoning counts too).
GRAMMAR_BREAKDOWN_MAX_OUTPUT_TOKENS = 2000


def _unwrap_list(data):
    """JSON mode answers with an object, so the asked-for array can come wrapped in one
    (``{"notes": [...]}``): take the object's only list value."""
    if isinstance(data, dict):
        lists = [v for v in data.values() if isinstance(v, list)]
        if len(lists) == 1:
            return lists[0]
    return data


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
    *,
    model: Optional[str] = None,
) -> None:
    """
    Delete the cached breakdown for lemma + language: one model's version, or every
    model's when ``model`` is None. Caller must commit.
    """
    explanation_language_code = explanation_language_code.lower().strip()
    if not explanation_language_code:
        return
    stmt = select(GrammarBreakdown).where(
        GrammarBreakdown.lemma_id == lemma_id,
        GrammarBreakdown.explanation_language_code == explanation_language_code,
    )
    if model is not None:
        stmt = stmt.where(GrammarBreakdown.model == model)
    rows = session.exec(stmt).all()
    for row in rows:
        session.delete(row)
    if rows:
        session.flush()


def _versions(session: Session, lemma_id: int, explanation_language_code: str) -> list[GrammarBreakdown]:
    return list(
        session.exec(
            select(GrammarBreakdown).where(
                GrammarBreakdown.lemma_id == lemma_id,
                GrammarBreakdown.explanation_language_code == explanation_language_code,
            )
        ).all()
    )


def pinned_orders(
    session: Session, lemma_ids: Sequence[int], order: Sequence[str]
) -> dict[int, list[str]]:
    """Per lemma, the breakdown models to look in: only the model of the lemma version this
    order shows, so the notes are always about the text on the card. A lemma without
    versions (a person typed it) keeps the whole order."""
    versions = versions_by_lemma(session, lemma_ids)
    out: dict[int, list[str]] = {}
    for lemma_id in lemma_ids:
        shown = pick_version(versions.get(lemma_id, []), order)
        out[lemma_id] = [shown.model] if shown is not None else list(order)
    return out


def _pick_valid(
    rows: Sequence[GrammarBreakdown],
    entry_kind: str,
    order: Sequence[str],
) -> tuple[Optional[GrammarBreakdown], Optional[list[dict[str, str]]]]:
    """The version a user with this model order sees, among the usable ones."""
    parsed = {
        id(row): items
        for row in rows
        if (items := _parse_valid_breakdown_items(row.explanation, entry_kind)) is not None
    }
    row = pick_version([r for r in rows if id(r) in parsed], order)
    return (row, parsed[id(row)]) if row is not None else (None, None)


def delete_all_breakdowns_for_lemma(
    session: Session, lemma_id: int, *, model: Optional[str] = None
) -> None:
    """
    Delete all cached grammar_breakdown rows for a lemma (every explanation_language): every
    model's, or one model's when ``model`` is given. Caller must commit. Used when lemma
    text / entry_kind changes so cache cannot stay stale.
    """
    if lemma_id <= 0:
        return
    stmt = select(GrammarBreakdown).where(GrammarBreakdown.lemma_id == lemma_id)
    if model is not None:
        stmt = stmt.where(GrammarBreakdown.model == model)
    rows = session.exec(stmt).all()
    for row in rows:
        session.delete(row)
    if rows:
        session.flush()


def get_existing_breakdown(
    session: Session,
    lemma_id: int,
    explanation_language_code: str,
    order: Optional[Sequence[str]] = None,
) -> list[dict[str, str]] | None:
    """
    Return the cached breakdown for lemma + language a user with this model order sees
    (default: the newest), else None. Does not create or count toward quota.
    """
    explanation_language_code = explanation_language_code.lower().strip()
    if not explanation_language_code:
        return None
    lemma = session.get(Lemma, lemma_id)
    if not lemma:
        return None
    entry_kind = lemma_entry_kind_str(lemma.entry_kind)
    rows = _versions(session, lemma_id, explanation_language_code)
    rank = order if order is not None else model_order("text")
    _row, items = _pick_valid(rows, entry_kind, pinned_orders(session, [lemma_id], rank)[lemma_id])
    return items


def batch_cached_breakdown_responses_for_dictionary(
    session: Session,
    lemma_ids: List[int],
    explanation_language_code: str,
    order: Optional[Sequence[str]] = None,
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

    rows_by_lemma: dict[int, list[GrammarBreakdown]] = {}
    for row in rows:
        rows_by_lemma.setdefault(row.lemma_id, []).append(row)
    model_rank = order if order is not None else model_order("text")
    pinned = pinned_orders(session, list(rows_by_lemma), model_rank)

    out: dict[int, GrammarBreakdownResponse] = {}
    for lemma_rows in rows_by_lemma.values():
        lem = lemma_by_id.get(lemma_rows[0].lemma_id)
        if not lem:
            continue
        row, items_raw = _pick_valid(
            lemma_rows, lemma_entry_kind_str(lem.entry_kind), pinned[lemma_rows[0].lemma_id]
        )
        if row is None or not items_raw:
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
    order: Optional[Sequence[str]] = None,
) -> list[dict[str, str]]:
    """
    Get grammatical breakdown for a lemma in the given explanation language: the version
    of the first model in ``order`` that has one (default: the newest). When none has
    one, generates it with the current model and stores it as that model's version
    (``order=[current_model("text")]`` reruns an item with the current model).

    Args:
        session: DB session (caller must commit if new row is created).
        lemma_id: Lemma ID.
        explanation_language_code: Language code for explanations (e.g. user's native). Must exist in languages.

    Returns:
        List of dicts: word lemmas use keys feature + explanation; others use word_group + explanation.

    Raises:
        ValueError: Lemma not found, language not found, or LLM returned invalid data.
        Exception: LLM (lfd-llm) errors.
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

    # 1. Look up existing versions (kind-aware validation)
    model_rank = order if order is not None else model_order("text")
    pinned = pinned_orders(session, [lemma_id], model_rank)[lemma_id]
    shown = pick_version(versions_by_lemma(session, [lemma_id]).get(lemma_id, []), model_rank)
    generating_model = current_model("text")
    # The lemma version the breakdown goes with: the one shown (pinned), else the current model's.
    # A breakdown is stored under that version's model, so with an older version shown the
    # current model writes it from that version's text and it is kept as that model's.
    target = shown.model if shown is not None else generating_model
    versions = _versions(session, lemma_id, explanation_language_code)
    _row, parsed = _pick_valid(versions, entry_kind, pinned)
    if parsed is not None:
        return parsed
    for stale in versions:
        if stale.model == target:
            current_items = _parse_valid_breakdown_items(stale.explanation, entry_kind)
            if current_items is not None:
                # Valid, but its model is not in ``model_rank`` (e.g. left off the admin's list):
                # generating again would only make the same row, at an LLM call per request.
                return current_items
            logger.warning(
                "Removing unusable grammar_breakdown id=%s for lemma_id=%s lang=%s",
                stale.id,
                lemma_id,
                explanation_language_code,
            )
            delete_breakdown(session, lemma_id, explanation_language_code, model=target)

    if shown is None and target not in pinned_orders(session, [lemma_id], model_order("text"))[lemma_id]:
        raise ValueError(
            f"Lemma {lemma_id} has no {target} version: its notes would not be shown; make the lemma first."
        )
    phrase, meaning, note = breakdown_source(session, lemma, target)
    lang = session.get(Language, explanation_language_code)
    if not lang:
        raise ValueError(f"Explanation language '{explanation_language_code}' is not supported")

    if lemma.language_code.lower() not in LANGUAGE_CODE_TO_NAME:
        raise ValueError(f"Lemma language '{lemma.language_code}' is not supported for breakdown")

    # 3. Call the LLM (static rules first in user prompt; surface text after delimiter).
    # An empty or misshapen answer is asked for once more.
    prompt = build_grammar_breakdown_user_prompt(
        phrase,
        lemma.language_code,
        explanation_language_code,
        entry_kind,
        meaning=meaning,
        note=note,
    )
    for attempt in range(1, _GENERATION_ATTEMPTS + 1):
        data, token_usage = call_llm_json(
            prompt=prompt,
            feature="vocab_breakdown",
            max_output_tokens=GRAMMAR_BREAKDOWN_MAX_OUTPUT_TOKENS,
            reasoning=CARD_REASONING,
        )
        if captured_usage is not None:
            captured_usage.update(add_usage(captured_usage or None, token_usage))
        try:
            items = parse_llm_breakdown(data, entry_kind)
            break
        except ValueError as e:
            if attempt == _GENERATION_ATTEMPTS:
                raise
            logger.warning("grammar breakdown lemma_id=%s: %s; asking again", lemma_id, e)

    made_by = str(token_usage.get("model_name") or writer("vocab_breakdown") or generating_model)
    return store_breakdown(session, lemma_id, explanation_language_code, entry_kind, items, target,
                           generated_by=made_by, prompt_version=breakdown_version(
                               lemma.language_code, explanation_language_code, entry_kind, note,
                           ))


def breakdown_source(session: Session, lemma: Lemma, model: str) -> tuple[str, str | None, VariantNote | None]:
    """The text to break down (as ``model``'s lemma version shows it) and, for a word, the card's
    English meaning, so the notes are about that sense."""
    phrase, word = breakdown_content(
        session, lemma.id, get_default_script_text_for_lemma(session, lemma.id), [model]
    )
    if not phrase or not phrase.strip():
        raise ValueError("Lemma has no term to break down")
    meaning = note = None
    if lemma_entry_kind_str(lemma.entry_kind) == "word":
        note = variant_note(lemma.language_code, word)
        concept = session.get(Concept, lemma.concept_id)
        if concept is not None and (concept.term or "").strip():
            meaning = concept.term.strip()
            if (concept.description or "").strip():
                meaning += f" - {concept.description.strip()}"
    return phrase.strip(), meaning, note


def parse_llm_breakdown(data: object, entry_kind: str) -> list[dict[str, str]]:
    """The model's answer -> stored items; ValueError when nothing usable came back."""
    data = _unwrap_list(data)
    if not isinstance(data, list):
        raise ValueError("LLM did not return a list")
    items: list[dict[str, str]] = []
    key = "feature" if entry_kind == "word" else "word_group"
    for item in data:
        if not isinstance(item, dict):
            continue
        label, expl = item.get(key), item.get("explanation")
        if isinstance(label, str) and isinstance(expl, str) and label.strip() and expl.strip():
            items.append({key: label.strip(), "explanation": expl.strip()})
    if entry_kind == "word":
        items = items[:_MAX_WORD_FEATURES]
    if not items:
        raise ValueError(f"LLM returned no valid {key}/explanation pairs")
    return items


def store_breakdown(
    session: Session,
    lemma_id: int,
    explanation_language_code: str,
    entry_kind: str,
    items: list[dict[str, str]],
    source_model: str,
    *,
    replace: bool = False,
    generated_by: str | None = None,
    prompt_version: str | None = None,
) -> list[dict[str, str]]:
    """Save ``items`` as ``source_model``'s version (the caller commits); a concurrent insert of the
    same version is reused. With ``replace`` a stored version of ``source_model`` is overwritten."""
    if replace:
        stored = session.exec(
            select(GrammarBreakdown).where(
                GrammarBreakdown.lemma_id == lemma_id,
                GrammarBreakdown.explanation_language_code == explanation_language_code,
                GrammarBreakdown.model == source_model,
            )
        ).first()
        if stored is not None:
            stored.explanation = json.dumps(items, ensure_ascii=False)
            stored.prompt_version = prompt_version
            stored.generated_by = generated_by or source_model
            stored.created_at = datetime.utcnow()
            session.add(stored)
            session.flush()
            return items
    row = GrammarBreakdown(
        lemma_id=lemma_id,
        explanation_language_code=explanation_language_code,
        explanation=json.dumps(items, ensure_ascii=False),
        model=source_model,
        generated_by=generated_by or source_model,
        prompt_version=prompt_version,
    )
    try:
        # Savepoint keeps caller transaction usable if concurrent writer inserted first.
        with session.begin_nested():
            session.add(row)
            session.flush()
        return items
    except IntegrityError:
        existing_after_race = session.exec(
            select(GrammarBreakdown).where(
                GrammarBreakdown.lemma_id == lemma_id,
                GrammarBreakdown.explanation_language_code == explanation_language_code,
                GrammarBreakdown.model == source_model,
            )
        ).first()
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
