"""
Service for grammatical breakdown of lemmas (word groups + one-sentence explanations).
Uses Gemini to generate and caches results in grammar_breakdown table.
"""
import json
import logging
from sqlmodel import Session, select

from app.models.enums import LemmaEntryKind
from app.models.models import Lemma, GrammarBreakdown, Language
from app.services.lemma_script_service import get_default_script_text_for_lemma
from app.services.prompt_service import generate_grammar_breakdown_prompt, LANGUAGE_CODE_TO_NAME
from app.services.llm_service import call_gemini_api

logger = logging.getLogger(__name__)

_ALLOWED_ENTRY_KINDS = frozenset({"word", "phrase", "sentence"})


def _entry_kind_for_prompt(raw: object) -> str:
    """Normalize DB/ORM value (Enum or plain str) for prompt routing."""
    if isinstance(raw, LemmaEntryKind):
        return raw.value
    if isinstance(raw, str):
        s = raw.strip().lower()
        return s if s in _ALLOWED_ENTRY_KINDS else LemmaEntryKind.SENTENCE.value
    v = getattr(raw, "value", None)
    if isinstance(v, str) and v.strip().lower() in _ALLOWED_ENTRY_KINDS:
        return v.strip().lower()
    return LemmaEntryKind.SENTENCE.value


def _parse_valid_breakdown_items(explanation: str) -> list[dict[str, str]] | None:
    """If stored JSON matches API expectations, return items; else None (same rules as GET handler)."""
    try:
        data = json.loads(explanation)
    except json.JSONDecodeError:
        return None
    if not (
        isinstance(data, list)
        and all(
            isinstance(item, dict) and "word_group" in item and "explanation" in item
            for item in data
        )
    ):
        return None
    return [{"word_group": item["word_group"], "explanation": item["explanation"]} for item in data]


def stored_breakdown_explanation_is_valid(explanation: str) -> bool:
    """True iff GET /grammar-breakdown .../exists would report a usable cache for this payload."""
    return _parse_valid_breakdown_items(explanation) is not None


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
    stmt = select(GrammarBreakdown).where(
        GrammarBreakdown.lemma_id == lemma_id,
        GrammarBreakdown.explanation_language_code == explanation_language_code,
    )
    existing = session.exec(stmt).first()
    if not existing:
        return None
    return _parse_valid_breakdown_items(existing.explanation)


def get_or_create_breakdown(
    session: Session,
    lemma_id: int,
    explanation_language_code: str,
) -> list[dict[str, str]]:
    """
    Get grammatical breakdown for a lemma in the given explanation language.
    If not cached, generates via Gemini and stores the result.

    Args:
        session: DB session (caller must commit if new row is created).
        lemma_id: Lemma ID.
        explanation_language_code: Language code for explanations (e.g. user's native). Must exist in languages.

    Returns:
        List of {"word_group": str, "explanation": str}.

    Raises:
        ValueError: Lemma not found, language not found, or LLM returned invalid data.
        Exception: Gemini API or key errors.
    """
    explanation_language_code = explanation_language_code.lower().strip()
    if not explanation_language_code:
        raise ValueError("explanation_language_code is required")

    # 1. Look up existing
    stmt = select(GrammarBreakdown).where(
        GrammarBreakdown.lemma_id == lemma_id,
        GrammarBreakdown.explanation_language_code == explanation_language_code,
    )
    existing = session.exec(stmt).first()
    if existing:
        parsed = _parse_valid_breakdown_items(existing.explanation)
        if parsed is not None:
            return parsed
        logger.warning(
            "Removing unusable grammar_breakdown id=%s for lemma_id=%s lang=%s",
            existing.id,
            lemma_id,
            explanation_language_code,
        )
        delete_breakdown(session, lemma_id, explanation_language_code)

    # 2. Load lemma and validate explanation language
    lemma = session.get(Lemma, lemma_id)
    if not lemma:
        raise ValueError(f"Lemma with ID {lemma_id} not found")
    phrase = get_default_script_text_for_lemma(session, lemma_id)
    if not phrase or not phrase.strip():
        raise ValueError("Lemma has no term to break down")

    lang = session.get(Language, explanation_language_code)
    if not lang:
        raise ValueError(f"Explanation language '{explanation_language_code}' is not supported")

    if lemma.language_code.lower() not in LANGUAGE_CODE_TO_NAME:
        raise ValueError(f"Lemma language '{lemma.language_code}' is not supported for breakdown")

    # 3. Call Gemini
    prompt = generate_grammar_breakdown_prompt(
        phrase=phrase.strip(),
        phrase_language_code=lemma.language_code,
        explanation_language_code=explanation_language_code,
        entry_kind=_entry_kind_for_prompt(lemma.entry_kind),
    )
    data, _ = call_gemini_api(prompt=prompt)

    if not isinstance(data, list):
        raise ValueError("LLM did not return a list")

    items: list[dict[str, str]] = []
    for item in data:
        if not isinstance(item, dict):
            continue
        wg = item.get("word_group")
        expl = item.get("explanation")
        if isinstance(wg, str) and isinstance(expl, str):
            items.append({"word_group": wg.strip(), "explanation": expl.strip()})

    if not items:
        raise ValueError("LLM returned no valid word_group/explanation pairs")

    # 4. Store and return
    explanation_json = json.dumps(items, ensure_ascii=False)
    row = GrammarBreakdown(
        lemma_id=lemma_id,
        explanation_language_code=explanation_language_code,
        explanation=explanation_json,
    )
    session.add(row)
    session.flush()
    return items
