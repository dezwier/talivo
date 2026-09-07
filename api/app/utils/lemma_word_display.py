"""Display helpers for lemma word metadata (dictionary / export parity)."""
from __future__ import annotations

from typing import Optional

from sqlmodel import Session

from app.models.enums import LemmaEntryKind, LemmaGender
from app.models.lemma import Lemma
from app.models.lemma_word import LemmaWord
from app.services.lemma_service.service import get_language_capabilities
from app.utils.ipa import normalize_ipa

_GENDER_ABBREV: dict[str, str] = {
    LemmaGender.MASCULINE.value: "m.",
    LemmaGender.FEMININE.value: "f.",
    LemmaGender.NEUTER.value: "n.",
    LemmaGender.COMMON.value: "c.",
    LemmaGender.UTER.value: "u.",
    LemmaGender.ANIMATE.value: "anim.",
    LemmaGender.INANIMATE.value: "inan.",
    LemmaGender.PERSONAL.value: "pers.",
    LemmaGender.IMPERSONAL.value: "impers.",
    LemmaGender.VIRILE.value: "vir.",
    LemmaGender.NONVIRILE.value: "nonvir.",
    LemmaGender.HUMAN.value: "hum.",
    LemmaGender.NONHUMAN.value: "nonhum.",
    LemmaGender.OTHER.value: "oth.",
}


def format_ipa_for_display(raw_ipa: str | None) -> str | None:
    normalized = normalize_ipa(raw_ipa)
    if not normalized:
        return None
    return f"/{normalized}/"


def lemma_word_metadata_line(
    word: LemmaWord | None,
    *,
    show_gender: bool,
    show_article: bool,
) -> str | None:
    """Gender / article / POS line (no IPA), matching Flutter dictionary cards."""
    if word is None:
        return None
    segments: list[str] = []
    if show_gender and word.gender is not None:
        gender_key = (
            word.gender.value
            if isinstance(word.gender, LemmaGender)
            else str(word.gender).strip().lower()
        )
        abbrev = _GENDER_ABBREV.get(gender_key)
        if abbrev:
            segments.append(abbrev)
    if show_article:
        article = (word.article or "").strip()
        if article:
            segments.append(article)
    pos = (word.pos or "").strip()
    if pos:
        segments.append(pos)
    if not segments:
        return None
    return " · ".join(segments)


def lemma_ipa_and_word_metadata_line(
    lemma: Lemma,
    session: Session,
    *,
    language_caps_cache: dict[str, tuple[bool, bool]] | None = None,
) -> str | None:
    """Combined `/ipa/ · m. · het · noun` line for export and print layouts."""
    parts: list[str] = []
    ipa_display = format_ipa_for_display(lemma.ipa)
    if ipa_display:
        parts.append(ipa_display)

    entry_kind = (
        lemma.entry_kind.value
        if hasattr(lemma.entry_kind, "value")
        else str(lemma.entry_kind)
    )
    if str(entry_kind).lower() == LemmaEntryKind.WORD.value:
        lang = lemma.language_code.strip().lower()
        cache = language_caps_cache if language_caps_cache is not None else {}
        if lang not in cache:
            cache[lang] = get_language_capabilities(session, lang)
        show_gender, show_article = cache[lang]
        meta = lemma_word_metadata_line(
            lemma.word_features,
            show_gender=show_gender,
            show_article=show_article,
        )
        if meta:
            parts.append(meta)

    if not parts:
        return None
    return " · ".join(parts)
