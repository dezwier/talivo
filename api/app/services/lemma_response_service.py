"""
Lemma → HTTP response assembly.

Pure transformation helpers: take ORM/dict inputs and emit `LemmaResponse`
payloads. Lives in the service layer so endpoint modules stay thin
(deps + service call + return) and so tests can exercise the shape without
spinning up a TestClient.
"""
from __future__ import annotations

from app.models.models import Lemma
from app.schemas.lemma import LemmaResponse, LemmaWordData
from app.utils.text_utils import ensure_capitalized


def build_lemma_response(
    lemma: Lemma,
    script_texts: list[dict[str, object]] | None = None,
) -> LemmaResponse:
    """Assemble a [LemmaResponse] from a [Lemma] row and its script-text rows.

    The translation field is filled from the script text marked default; if
    none is marked default, the first row is used. The text is capitalized via
    `ensure_capitalized` to match historical behavior.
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
            )
            if lemma.word_features is not None
            else None
        ),
    )
