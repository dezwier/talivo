"""
Helpers for script-aware lemma generation and persistence.
"""
from typing import Any

from sqlmodel import Session, select

from app.models.models import LanguageScript, Lemma, LemmaScript, Script
from app.script_config import COMPUTED_ROMANIZATION
from app.utils import geez_romanize
from app.utils.text_utils import ensure_capitalized

# A script whose text is not written by anyone but copied from another script of the same
# lemma: Tengwar holds the Latin text, and is drawn in Tengwar letters where it is shown
# (app/utils/tengwar_transcribe.py). So it is never asked of the model or of an editor.
DERIVED_SCRIPT_SOURCE = {"tengwar": "latin"}
# The script (``script.code``) a language's text in Latin letters is stored in.
ROMANIZED_SCRIPT = "latin_translit"


def get_language_scripts(
    session: Session,
    language_code: str,
    *,
    visible_only: bool = False,
) -> list[tuple[LanguageScript, Script]]:
    """Return configured scripts for a language ordered by learning_order."""
    query = (
        select(LanguageScript, Script)
        .join(Script, Script.id == LanguageScript.script_id)
        .where(LanguageScript.language_code == language_code)
    )
    if visible_only:
        query = query.where(Script.show_in_app == True)  # noqa: E712
    return list(
        session.exec(
            query.order_by(LanguageScript.learning_order.asc())
        ).all()
    )


def build_script_prompt_metadata(
    session: Session,
    language_code: str,
) -> list[dict[str, object]]:
    """Build prompt metadata payload for the language's scripts."""
    language_scripts = get_language_scripts(session, language_code)
    if not language_scripts:
        raise ValueError(f"No script configuration found for language: {language_code}")

    return [
        {
            "script_code": script.code,
            "script_name": script.name,
            "script_type": script.type,
            "is_default": ls.is_default,
        }
        for ls, script in language_scripts
        if script.code not in DERIVED_SCRIPT_SOURCE
    ]


def extract_script_texts(llm_data: Any) -> dict[str, str]:
    """Extract script texts from LLM output."""
    if not isinstance(llm_data, dict):
        return {}

    scripts_value = llm_data.get("scripts")
    if isinstance(scripts_value, dict):
        return {
            str(code).strip().lower(): str(text).strip()
            for code, text in scripts_value.items()
            if str(code).strip() and str(text).strip()
        }

    if isinstance(scripts_value, list):
        result: dict[str, str] = {}
        for row in scripts_value:
            if not isinstance(row, dict):
                continue
            code = str(row.get("script_code") or "").strip().lower()
            text = str(row.get("text") or "").strip()
            if code and text:
                result[code] = text
        return result

    return {}


def validate_and_collect_script_texts(
    session: Session,
    language_code: str,
    llm_data: Any,
) -> tuple[dict[str, str], str]:
    """Validate LLM script payload and return normalized script text map plus default script code."""
    language_scripts = get_language_scripts(session, language_code)
    if not language_scripts:
        raise ValueError(f"No script configuration found for language: {language_code}")

    allowed_codes = {script.code for _, script in language_scripts} - set(DERIVED_SCRIPT_SOURCE)
    default_script = next((script for ls, script in language_scripts if ls.is_default), language_scripts[0][1])
    default_script_code = default_script.code

    script_texts = extract_script_texts(llm_data)
    normalized = {
        code: ensure_capitalized(text)
        for code, text in script_texts.items()
        if code in allowed_codes and text.strip()
    }

    # A romanization the script itself gives (Amharic) is respelled by code: the model's own is
    # read only for what the spelling does not say (doubled consonants, silent vowels).
    source = COMPUTED_ROMANIZATION.get((language_code or "").strip().lower())
    if source == "geez" and normalized.get(source) and ROMANIZED_SCRIPT in allowed_codes:
        respelled = geez_romanize.romanize(normalized[source], hint=normalized.get(ROMANIZED_SCRIPT))
        if respelled:
            normalized[ROMANIZED_SCRIPT] = ensure_capitalized(respelled)

    default_script_text = normalized.get(default_script_code)
    if not default_script_text:
        raise ValueError(
            f"Missing script text for default script '{default_script_code}' ({language_code})"
        )

    return normalized, default_script_code


def upsert_lemma_scripts(
    session: Session,
    lemma_id: int,
    script_texts: dict[str, str],
) -> None:
    """Insert/update script-specific texts for a lemma.

    A derived script the lemma's language has (Tengwar for Elvish) follows its source: it
    takes the source's text whenever that is written, and no text of its own.
    """
    if not script_texts:
        return
    script_texts = {c: t for c, t in script_texts.items() if c not in DERIVED_SCRIPT_SOURCE}
    derived = {d: script_texts[s] for d, s in DERIVED_SCRIPT_SOURCE.items() if s in script_texts}
    if derived:
        lemma = session.get(Lemma, lemma_id)
        has = {script.code for _, script in get_language_scripts(session, lemma.language_code)} if lemma else set()
        script_texts.update({code: text for code, text in derived.items() if code in has})
    if not script_texts:
        return

    script_rows = list(
        session.exec(
            select(Script).where(Script.code.in_(list(script_texts.keys())))  # type: ignore[arg-type]
        ).all()
    )
    script_id_by_code = {script.code: script.id for script in script_rows if script.id is not None}

    for script_code, text in script_texts.items():
        script_id = script_id_by_code.get(script_code)
        if script_id is None:
            continue
        existing = session.get(LemmaScript, (lemma_id, script_id))
        if existing is None:
            session.add(
                LemmaScript(
                    lemma_id=lemma_id,
                    script_id=script_id,
                    text=text.strip(),
                )
            )
        else:
            existing.text = text.strip()
            session.add(existing)


def upsert_default_script_text_for_language(
    session: Session,
    lemma_id: int,
    language_code: str,
    text: str,
) -> None:
    """Upsert text into the default script row for this lemma/language."""
    language_scripts = get_language_scripts(session, language_code)
    if not language_scripts:
        return
    default_script = next((script for ls, script in language_scripts if ls.is_default), language_scripts[0][1])
    upsert_lemma_scripts(session, lemma_id, {default_script.code: text.strip()})


def normalize_script_text_request(script_texts: Any) -> list[dict[str, str]]:
    """Normalize API script text request payload."""
    if not script_texts:
        return []
    out: list[dict[str, str]] = []
    for row in script_texts:
        if row is None:
            continue
        if hasattr(row, "model_dump"):
            row_map = row.model_dump()
        elif isinstance(row, dict):
            row_map = row
        else:
            continue
        script_code = str(row_map.get("script_code") or "").strip().lower()
        text = str(row_map.get("text") or "").strip()
        if script_code and text:
            out.append({"script_code": script_code, "text": text})
    return out


def build_lemma_script_payloads(
    session: Session,
    lemma_ids: list[int],
    *,
    visible_only: bool = True,
) -> dict[int, list[dict[str, object]]]:
    """Build script payloads grouped by lemma id for API responses."""
    if not lemma_ids:
        return {}

    query = (
        select(
            Lemma.id,
            Script.code,
            Script.name,
            Script.type,
            LanguageScript.is_default,
            LanguageScript.learning_order,
            LemmaScript.text,
            Script.learning_font_size,
            Script.show_in_app,
        )
        .select_from(Lemma)
        .join(
            LanguageScript,
            LanguageScript.language_code == Lemma.language_code,
        )
        .join(Script, Script.id == LanguageScript.script_id)
        .outerjoin(
            LemmaScript,
            (LemmaScript.lemma_id == Lemma.id)
            & (LemmaScript.script_id == LanguageScript.script_id),
        )
        .where(Lemma.id.in_(lemma_ids))  # type: ignore[arg-type]
    )
    if visible_only:
        query = query.where(Script.show_in_app == True)  # noqa: E712
    rows = session.exec(
        query.order_by(Lemma.id.asc(), LanguageScript.learning_order.asc())
    ).all()

    payloads: dict[int, list[dict[str, object]]] = {}
    for row in rows:
        lemma_id = int(row[0])
        payloads.setdefault(lemma_id, []).append(
            {
                "script_code": str(row[1]),
                "script_name": str(row[2]),
                "script_type": str(row[3]),
                "is_default": bool(row[4]),
                "learning_order": int(row[5]),
                "text": str(row[6] or ""),
                "learning_font_size": float(row[7] or 1.2),
                "show_in_app": bool(row[8]),
            }
        )
    return payloads


def build_default_script_text_subquery(
    language_codes: list[str] | None = None,
):
    """Return a subquery exposing each lemma's default script text."""
    query = (
        select(
            Lemma.id.label("lemma_id"),
            Lemma.concept_id.label("concept_id"),
            Lemma.language_code.label("language_code"),
            LemmaScript.text.label("default_text"),
        )
        .select_from(Lemma)
        .join(
            LanguageScript,
            (LanguageScript.language_code == Lemma.language_code)
            & (LanguageScript.is_default == True),  # noqa: E712
        )
        .join(
            LemmaScript,
            (LemmaScript.lemma_id == Lemma.id)
            & (LemmaScript.script_id == LanguageScript.script_id),
        )
        .where(
            LemmaScript.text.isnot(None),
            LemmaScript.text != "",
        )
    )
    if language_codes:
        query = query.where(Lemma.language_code.in_(language_codes))
    return query.subquery()


def build_pronunciation_script_text_subquery(
    language_codes: list[str] | None = None,
):
    """Return a subquery exposing each lemma's pronunciation script text."""
    query = (
        select(
            Lemma.id.label("lemma_id"),
            Lemma.concept_id.label("concept_id"),
            Lemma.language_code.label("language_code"),
            LemmaScript.text.label("pronunciation_text"),
        )
        .select_from(Lemma)
        .join(
            LanguageScript,
            (LanguageScript.language_code == Lemma.language_code)
            & (LanguageScript.is_pronunciation == True),  # noqa: E712
        )
        .join(
            LemmaScript,
            (LemmaScript.lemma_id == Lemma.id)
            & (LemmaScript.script_id == LanguageScript.script_id),
        )
        .where(
            LemmaScript.text.isnot(None),
            LemmaScript.text != "",
        )
    )
    if language_codes:
        query = query.where(Lemma.language_code.in_(language_codes))
    return query.subquery()


def get_default_script_texts_for_lemmas(
    session: Session,
    lemma_ids: list[int],
) -> dict[int, str]:
    """Return default script text keyed by lemma id."""
    if not lemma_ids:
        return {}
    subquery = build_default_script_text_subquery()
    rows = session.exec(
        select(subquery.c.lemma_id, subquery.c.default_text).where(
            subquery.c.lemma_id.in_(lemma_ids)
        )
    ).all()
    return {
        int(row[0]): str(row[1]).strip()
        for row in rows
        if row[0] is not None and str(row[1] or "").strip()
    }


def get_default_script_text_for_lemma(
    session: Session,
    lemma_id: int,
) -> str | None:
    """Return the lemma's default script text when available."""
    return get_default_script_texts_for_lemmas(session, [lemma_id]).get(lemma_id)


def get_pronunciation_script_texts_for_lemmas(
    session: Session,
    lemma_ids: list[int],
) -> dict[int, str]:
    """Return pronunciation script text keyed by lemma id."""
    if not lemma_ids:
        return {}
    subquery = build_pronunciation_script_text_subquery()
    rows = session.exec(
        select(subquery.c.lemma_id, subquery.c.pronunciation_text).where(
            subquery.c.lemma_id.in_(lemma_ids)
        )
    ).all()
    return {
        int(row[0]): str(row[1]).strip()
        for row in rows
        if row[0] is not None and str(row[1] or "").strip()
    }


def get_pronunciation_script_text_for_lemma(
    session: Session,
    lemma_id: int,
) -> str | None:
    """Return the lemma's pronunciation script text when available."""
    return get_pronunciation_script_texts_for_lemmas(session, [lemma_id]).get(lemma_id)
