"""Lemma content keeps one version per AI text model.

Lemma ids carry every user's progress, and lemma_script text is what search, sorting,
filters and cards join on, so a lemma keeps one set of canonical rows (lemma, lemma_script,
lemma_word). Next to them, ``lemma_version`` keeps each model's generated content (ipa,
description, entry_kind, scripts by script id, word data). Older versions are never
overwritten by a newer model; they are the fallback (``ai_model_service``).

- Generating a lemma (worker, sync batch, admin regenerate, vocab_lemma) writes the
  canonical rows as before and stores the content as the version of the model that made
  it, replacing only that model's version. Each time, that model's grammar breakdowns of
  the lemma are dropped (made again from the new text); other models' breakdowns belong to
  their own versions. This holds for a concept in no deck too.
- Rerunning (``vocab_lemma --rerun``) stores only the current model's version: canonical
  rows, ids and user progress stay as they are.
- User edits change the canonical rows only. They win: a field is overlaid only while its
  canonical value is AI output, i.e. equals that field in one of the lemma's versions. An
  edited field matches none, so every user sees the edit. (Edits made before versions
  existed were recorded as gpt-5-mini output by migration 189 and cannot be told apart.)
- Serving: where the user is known (dictionary, lessons, a concept's lemmas), each AI field
  shows the version of the user's text model (else the next one down the admin's list)
  when it differs from the canonical value. With "newest" and the canonical rows holding
  the newest model's output, nothing changes. entry_kind stays canonical (it decides how
  breakdowns and filters treat the lemma); word data is overlaid only between versions of
  the same entry kind.
- Audio follows the text shown: a clip per spoken text (``audio_clips.py``).
"""
from __future__ import annotations

import json
import logging
from datetime import datetime
from typing import Any, Iterable, Optional, Sequence

from sqlalchemy import delete
from sqlmodel import Session, select

from app.models.enums import LemmaEntryKind, LemmaGender
from app.models.models import LanguageScript, Lemma, LemmaVersion, Script
from app.services.ai_model_service import admin_models, pick_version

logger = logging.getLogger(__name__)

TEXT_FIELDS = ("ipa", "description")
GENERATED_FIELDS = ("variant_kind", "variant_text", "details")
WORD_FIELDS = ("pos", "gender", "article", "example_sentence", *GENERATED_FIELDS)
_CHUNK = 1000


def _value(raw: Any) -> Any:
    return raw.value if hasattr(raw, "value") else raw


def _norm(raw: Any) -> Optional[str]:
    raw = _value(raw)
    if raw is None:
        return None
    text = str(raw).strip()
    return text or None


def _same(a: Any, b: Any) -> bool:
    return _norm(a) == _norm(b)


def parse_content(version: LemmaVersion) -> dict[str, Any]:
    try:
        data = json.loads(version.content or "{}")
    except (TypeError, ValueError):
        logger.warning("Unreadable lemma_version lemma_id=%s model=%s", version.lemma_id, version.model)
        return {}
    return data if isinstance(data, dict) else {}


# --- Writing ---------------------------------------------------------------------------------


def content_from_llm(session: Session, llm_data: dict, script_texts: dict[str, str]) -> dict[str, Any]:
    """A validated LLM result as version content (script codes become script ids)."""
    ids = dict(
        session.exec(select(Script.code, Script.id).where(Script.code.in_(list(script_texts)))).all()
    ) if script_texts else {}
    entry_kind = str(_value(llm_data.get("entry_kind")) or "")
    word = llm_data.get("lemma_word")
    return {
        "ipa": llm_data.get("ipa"),
        "description": llm_data.get("description"),
        "entry_kind": entry_kind,
        "scripts": {str(ids[code]): text.strip() for code, text in script_texts.items() if code in ids},
        "word": (
            {
                key: _value(word.get(key)) for key in WORD_FIELDS
                if key != "details" or word.get(key)
            }
            if entry_kind == LemmaEntryKind.WORD.value and isinstance(word, dict)
            else None
        ),
    }


def store_version(session: Session, lemma_id: int, model: str, content: dict[str, Any],
                  *, prompt_version: str | None = None) -> LemmaVersion:
    """Save ``model``'s version of a lemma, replacing only that model's. Caller commits.

    A grammar breakdown belongs to the lemma version of its model (it is shown with it), so
    ``model``'s breakdowns of this lemma go whenever the model makes the lemma again, even
    when the text came out the same: the breakdown prefill makes them again from this one."""
    from app.models.models import GrammarBreakdown

    text = json.dumps(content, ensure_ascii=False)
    version = session.get(LemmaVersion, (lemma_id, model))
    if version is None:
        version = LemmaVersion(lemma_id=lemma_id, model=model, content=text)
    elif version.content != text or version.prompt_version != prompt_version:
        version.content = text
        version.created_at = datetime.utcnow()
    version.prompt_version = prompt_version
    session.add(version)
    session.exec(delete(GrammarBreakdown).where(
        GrammarBreakdown.lemma_id == lemma_id, GrammarBreakdown.model == model,
    ))
    session.flush()
    return version


def delete_versions(session: Session, lemma_ids: Iterable[int]) -> None:
    """Remove every version of these lemmas (before deleting the lemmas). Caller commits."""
    ids = sorted({int(i) for i in lemma_ids if i is not None})
    for start in range(0, len(ids), _CHUNK):
        session.exec(delete(LemmaVersion).where(LemmaVersion.lemma_id.in_(ids[start:start + _CHUNK])))


# --- Reading ---------------------------------------------------------------------------------


def versions_by_lemma(session: Session, lemma_ids: Iterable[int]) -> dict[int, list[LemmaVersion]]:
    ids = sorted({int(i) for i in lemma_ids if i is not None})
    out: dict[int, list[LemmaVersion]] = {}
    for start in range(0, len(ids), _CHUNK):
        rows = session.exec(
            select(LemmaVersion).where(LemmaVersion.lemma_id.in_(ids[start:start + _CHUNK]))
        ).all()
        for row in rows:
            out.setdefault(row.lemma_id, []).append(row)
    return out


def default_script_ids(session: Session, lemma_ids: Iterable[int]) -> dict[int, int]:
    """Lemma id -> its language's default script id."""
    ids = sorted({int(i) for i in lemma_ids if i is not None})
    out: dict[int, int] = {}
    for start in range(0, len(ids), _CHUNK):
        rows = session.exec(
            select(Lemma.id, LanguageScript.script_id)
            .join(LanguageScript, LanguageScript.language_code == Lemma.language_code)
            .where(Lemma.id.in_(ids[start:start + _CHUNK]), LanguageScript.is_default == True)  # noqa: E712
        ).all()
        out.update({int(lemma_id): int(script_id) for lemma_id, script_id in rows})
    return out


def _is_ai(value: Any, options: Iterable[Any]) -> bool:
    return any(_same(value, option) for option in options)


def overlay(canonical: dict[str, Any], contents: Sequence[dict[str, Any]], picked: dict[str, Any]) -> dict[str, Any]:
    """The fields of ``picked`` to show instead of ``canonical``'s (see the module docstring)."""

    def take(new: Any, old: Any, options: Iterable[Any]) -> bool:
        return _norm(new) is not None and not _same(new, old) and _is_ai(old, options)

    out: dict[str, Any] = {}
    for field in TEXT_FIELDS:
        if take(picked.get(field), canonical.get(field), [c.get(field) for c in contents]):
            out[field] = picked.get(field)
    picked_scripts = picked.get("scripts") or {}
    scripts = {
        sid: picked_scripts.get(sid)
        for sid, text in (canonical.get("scripts") or {}).items()
        if take(picked_scripts.get(sid), text, [(c.get("scripts") or {}).get(sid) for c in contents])
    }
    if scripts:
        out["scripts"] = scripts
    canonical_word, picked_word = canonical.get("word"), picked.get("word")
    same_kind_word = picked_word and _same(picked.get("entry_kind"), canonical.get("entry_kind"))
    if canonical_word:
        word = {}
        if same_kind_word:
            same_kind = [c for c in contents if _same(c.get("entry_kind"), canonical.get("entry_kind"))]
            word = {
                key: picked_word.get(key)
                for key in WORD_FIELDS
                if key not in GENERATED_FIELDS
                and take(picked_word.get(key), canonical_word.get(key), [(c.get("word") or {}).get(key) for c in same_kind])
            }
        # Forms and variants are generated together. Clear stale values when the
        # chosen version omits them or an edit changes the displayed headword.
        aligned = same_kind_word and all(
            str(scripts.get(sid, text)).casefold() == str(picked_scripts[sid]).casefold()
            for sid, text in (canonical.get("scripts") or {}).items() if sid in picked_scripts
        )
        for key in GENERATED_FIELDS:
            value = picked_word.get(key) if aligned else None
            if value != canonical_word.get(key):
                word[key] = value
        if word:
            out["word"] = word
    return out


def _canonical_of(response: Any, sid_by_code: dict[str, int], translation_sid: Optional[int]) -> dict[str, Any]:
    scripts = {
        str(sid_by_code[entry.script_code]): entry.text
        for entry in response.script_texts or []
        if entry.script_code in sid_by_code
    }
    if translation_sid is not None and str(translation_sid) not in scripts and response.translation:
        scripts[str(translation_sid)] = response.translation
    word = response.lemma_word
    return {
        "ipa": response.ipa,
        "description": response.description,
        "entry_kind": _value(response.entry_kind),
        "scripts": scripts,
        "word": {key: _value(getattr(word, key)) for key in WORD_FIELDS} if word is not None else None,
    }


def apply_versions(session: Session, responses: Iterable[Any], order: Optional[Sequence[str]] = None) -> None:
    """Show, on lemma responses (LemmaResponse and subclasses), the AI fields of the version a
    user with this text model ``order`` sees (default: newest), and the audio clip of the
    text shown (audio_clips.py). A few queries per list."""
    from app.services.lemma_service.audio_clips import apply_audio

    targets = [r for r in responses if r is not None and getattr(r, "id", None) is not None]
    versions = versions_by_lemma(session, [r.id for r in targets])
    order = list(order) if order is not None else admin_models("text")
    apply_audio(session, targets, order, versions)  # the clip of the text shown
    targets = [r for r in targets if r.id in versions]
    if not targets:
        return
    codes = {entry.script_code for r in targets for entry in (r.script_texts or [])}
    sid_by_code = dict(session.exec(select(Script.code, Script.id).where(Script.code.in_(list(codes)))).all()) if codes else {}
    default_sids = default_script_ids(session, [r.id for r in targets])
    for response in targets:
        lemma_versions = versions[response.id]
        picked = pick_version(lemma_versions, order)
        if picked is None:
            continue
        translation_sid = response.script_id or default_sids.get(response.id)
        canonical = _canonical_of(response, sid_by_code, translation_sid)
        changes = overlay(canonical, [parse_content(v) for v in lemma_versions], parse_content(picked))
        if changes:
            _apply(response, changes, sid_by_code, translation_sid)


def _apply(response: Any, changes: dict[str, Any], sid_by_code: dict[str, int], translation_sid: Optional[int]) -> None:
    from app.utils.text_utils import ensure_capitalized

    for field in TEXT_FIELDS:
        if field in changes:
            setattr(response, field, changes[field])
    scripts = changes.get("scripts") or {}
    for entry in response.script_texts or []:
        sid = sid_by_code.get(entry.script_code)
        if sid is not None and str(sid) in scripts:
            entry.text = scripts[str(sid)]
    if translation_sid is not None and str(translation_sid) in scripts:
        response.translation = ensure_capitalized(str(scripts[str(translation_sid)]).strip())
    if "word" in changes and response.lemma_word is not None:
        for key, value in changes["word"].items():
            setattr(response.lemma_word, key, LemmaGender(value) if key == "gender" else value)


def default_text_as_shown(session: Session, lemma_id: int, canonical_text: Optional[str], order: Sequence[str]) -> Optional[str]:
    return breakdown_content(session, lemma_id, canonical_text, order)[0]


def breakdown_content(
    session: Session, lemma_id: int, canonical_text: Optional[str], order: Sequence[str],
) -> tuple[Optional[str], dict[str, Any]]:
    """Use only the selected version's word metadata, and only for its own headword."""
    lemma_versions = versions_by_lemma(session, [lemma_id]).get(lemma_id)
    sid = default_script_ids(session, [lemma_id]).get(lemma_id) if lemma_versions else None
    picked = pick_version(lemma_versions or [], order)
    if picked is None or sid is None:
        return canonical_text, {}
    content = parse_content(picked)
    changes = overlay(
        {"scripts": {str(sid): canonical_text}},
        [parse_content(v) for v in lemma_versions],
        content,
    )
    shown = (changes.get("scripts") or {}).get(str(sid), canonical_text)
    original = (content.get("scripts") or {}).get(str(sid))
    if shown and original and shown.casefold() == original.casefold():
        return shown, content.get("word") or {}
    return shown, {}
