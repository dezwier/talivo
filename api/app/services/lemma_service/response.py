"""
Lemma → HTTP response assembly.

Pure transformation helpers: take ORM/dict inputs and emit `LemmaResponse`
payloads. Lives in the service layer so endpoint modules stay thin
(deps + service call + return) and so tests can exercise the shape without
spinning up a TestClient.
"""
from __future__ import annotations

from typing import Iterable, List, Optional, Sequence

from sqlmodel import Session, select

from app.models.grammar_catalog import GrammarCatalog
from app.models.grammar_catalog_lemma import GrammarCatalogLemma
from app.models.models import Lemma
from app.schemas.lemma import (
    LemmaGrammarTagResponse,
    LemmaResponse,
    LemmaWithUserDataResponse,
    LemmaWordData,
)
from app.services.audio_service import get_lemma_audio_url
from app.services.grammar_catalog_service.cefr import fetch_cefr_by_grammar_catalog_ids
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
        audio_path=get_lemma_audio_url(lemma.id, version=lemma.audio_mtime) if lemma.id is not None else None,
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


def grammar_tags_by_lemma_id(
    session: Session,
    *,
    lemma_ids: Sequence[int],
    native_code: str,
) -> dict[int, list[LemmaGrammarTagResponse]]:
    """Build the per-lemma grammar-tag list, localized to ``native_code``.

    Skips badges whose grammar article has no localized title (avoids
    surfacing untranslated identifiers to clients).
    """
    if not lemma_ids or not native_code:
        return {}

    tag_rows = session.exec(
        select(
            GrammarCatalogLemma.lemma_id,
            GrammarCatalogLemma.grammar_catalog_id,
            GrammarCatalogLemma.confidence_score,
            GrammarCatalogLemma.is_primary,
        )
        .where(GrammarCatalogLemma.lemma_id.in_(lemma_ids))  # type: ignore[arg-type]
        .where(GrammarCatalogLemma.native_language_code == native_code)
        .order_by(
            GrammarCatalogLemma.lemma_id.asc(),
            GrammarCatalogLemma.is_primary.desc(),
            GrammarCatalogLemma.confidence_score.desc(),
        )
    ).all()

    catalog_ids = sorted(
        {
            int(row.grammar_catalog_id)
            for row in tag_rows
            if row.grammar_catalog_id is not None
        }
    )
    article_title_by_catalog_id: dict[int, str] = {}
    if catalog_ids:
        catalogs = session.exec(
            select(GrammarCatalog.id, GrammarCatalog.title)
            .where(GrammarCatalog.id.in_(catalog_ids))
        ).all()
        article_title_by_catalog_id = {
            int(row.id): str(row.title or "").strip()
            for row in catalogs
        }

    cefr_by_catalog_id = fetch_cefr_by_grammar_catalog_ids(session, catalog_ids)

    by_lemma: dict[int, list[LemmaGrammarTagResponse]] = {}
    for row in tag_rows:
        grammar_catalog_id = int(row.grammar_catalog_id)
        title = article_title_by_catalog_id.get(grammar_catalog_id, "").strip()
        if not title:
            # Skip unlabeled badges when no localized grammar article exists.
            continue
        lemma_id = int(row.lemma_id)
        cefr_val = cefr_by_catalog_id.get(grammar_catalog_id, "").strip()
        by_lemma.setdefault(lemma_id, []).append(
            LemmaGrammarTagResponse(
                grammar_catalog_id=grammar_catalog_id,
                title=title,
                confidence_score=float(row.confidence_score),
                is_primary=bool(row.is_primary),
                cefr=cefr_val or None,
            )
        )
    return by_lemma


def attach_grammar_tags(
    session: Session,
    lemmas: Iterable[Lemma],
    native_code: str,
    *,
    include_hidden_scripts: bool = False,
    text_order: Optional[Sequence[str]] = None,
) -> List[LemmaWithUserDataResponse]:
    """Build per-concept lemma responses with localized grammar tags; each shows the version
    of the user's text model (``text_order``, None: newest; lemma_service/versions.py).

    One DB roundtrip for script texts, one for grammar-catalog rows, one for
    grammar-article titles, one for CEFR. Empty result for an empty
    ``native_code`` (still attaches script texts so callers can fall back).
    """
    lemmas_list = list(lemmas)
    script_payloads = build_lemma_script_payloads(
        session,
        [lemma.id for lemma in lemmas_list if lemma.id is not None],
        visible_only=not include_hidden_scripts,
    )
    tags_by_lemma = grammar_tags_by_lemma_id(
        session,
        lemma_ids=[lemma.id for lemma in lemmas_list if lemma.id is not None],
        native_code=native_code,
    )

    result: List[LemmaWithUserDataResponse] = []
    for lemma in lemmas_list:
        base_response = build_lemma_response(
            lemma, script_payloads.get(lemma.id, [])
        )
        lemma_data = base_response.model_dump()
        lemma_data["grammar_tags"] = tags_by_lemma.get(lemma.id, [])
        result.append(LemmaWithUserDataResponse(**lemma_data))
    apply_versions(session, result, text_order)
    return result
