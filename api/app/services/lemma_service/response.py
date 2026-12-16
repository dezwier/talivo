"""
Lemma → HTTP response assembly.

Pure transformation helpers: take ORM/dict inputs and emit `LemmaResponse`
payloads. Lives in the service layer so endpoint modules stay thin
(deps + service call + return) and so tests can exercise the shape without
spinning up a TestClient.
"""
from __future__ import annotations

from typing import Iterable, List, Optional, Sequence

from sqlmodel import Session

from app.models.models import Lemma
from app.schemas.lemma import (
    LemmaResponse,
    LemmaWithUserDataResponse,
    LemmaWordData,
)
from app.services.lemma_service.script import build_lemma_script_payloads
from app.services.lemma_service.versions import apply_versions
from app.utils.text_utils import ensure_capitalized


def build_lemma_response(
    lemma: Lemma,
    script_texts: list[dict[str, object]] | None = None,
) -> LemmaResponse:
    """Assemble a [LemmaResponse] from a [Lemma] row and its script-text rows.

    The translation field is filled from the script text marked default; if
    none is marked default, the first row is used. The text is capitalized via
    `ensure_capitalized` to match historical behavior. ``audio_path`` is left empty: it
    depends on the text shown (``apply_versions``, or ``audio_clips.apply_audio``).
    """
    resolved_script_texts = script_texts or []
    default_text = ""
    for row in resolved_script_texts:
        if row.get("is_default") is True:
            default_text = str(row.get("text") or "").strip()
            break
    if not default_text and resolved_script_texts:
        default_text = str(resolved_script_texts[0].get("text") or "").strip()

    return LemmaResponse(
        id=lemma.id,
        concept_id=lemma.concept_id,
        language_code=lemma.language_code,
        translation=ensure_capitalized(default_text) if default_text else "",
        script_texts=resolved_script_texts,
        description=lemma.description,
        ipa=lemma.ipa,
        notes=lemma.notes,
        entry_kind=lemma.entry_kind,
        lemma_word=(
            LemmaWordData(
                pos=lemma.word_features.pos,
                gender=lemma.word_features.gender,
                article=lemma.word_features.article,
                example_sentence=lemma.word_features.example_sentence,
                variant_kind=lemma.word_features.variant_kind,
                variant_text=lemma.word_features.variant_text,
            )
            if lemma.word_features is not None
            else None
        ),
    )


def build_lemma_list_responses(
    session: Session,
    lemmas: Iterable[Lemma],
    *,
    include_hidden_scripts: bool = False,
    text_order: Optional[Sequence[str]] = None,
) -> List[LemmaWithUserDataResponse]:
    """Per-concept lemma responses with their script texts; each shows the version of the
    user's text model (``text_order``, None: newest; lemma_service/versions.py).

    ``grammar_tags`` stays empty: the old Course's lemma badges are gone (old app builds still
    read the field).
    """
    lemmas_list = list(lemmas)
    script_payloads = build_lemma_script_payloads(
        session,
        [lemma.id for lemma in lemmas_list if lemma.id is not None],
        visible_only=not include_hidden_scripts,
    )

    result: List[LemmaWithUserDataResponse] = []
    for lemma in lemmas_list:
        base_response = build_lemma_response(
            lemma, script_payloads.get(lemma.id, [])
        )
        lemma_data = base_response.model_dump()
        lemma_data["grammar_tags"] = []
        result.append(LemmaWithUserDataResponse(**lemma_data))
    apply_versions(session, result, text_order)
    return result
