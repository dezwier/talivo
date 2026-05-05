"""
Lemma service for business logic related to lemma generation and validation.
"""
import logging
from typing import Dict, Any, Optional, List
from sqlmodel import Session, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy import func
from datetime import datetime

from fastapi import HTTPException, status
from app.models.models import Lemma, Concept, Language
from app.models.lemma_word import LemmaWord
from app.models.enums import LemmaEntryKind, LemmaGender
from app.utils.text_utils import normalize_lemma_term, ensure_capitalized
from app.services.lemma_script_service import (
    build_default_script_text_subquery,
    upsert_lemma_scripts,
    validate_and_collect_script_texts,
)
from app.services.grammar_breakdown_service import delete_all_breakdowns_for_lemma
from app.services.grammar_breakdown_card_prefill import schedule_grammar_breakdown_prefill

logger = logging.getLogger(__name__)


def _schedule_grammar_breakdown_prefill_after_commit(lemma_id: Optional[int]) -> None:
    if lemma_id is not None and lemma_id > 0:
        schedule_grammar_breakdown_prefill(lemma_id)

ALLOWED_ENTRY_KINDS = {item.value for item in LemmaEntryKind}
ALLOWED_GENDERS = {item.value for item in LemmaGender}
ALLOWED_POS_ENGLISH = {
    "noun",
    "proper noun",
    "pronoun",
    "verb",
    "adjective",
    "adverb",
    "adposition",
    "preposition",
    "postposition",
    "determiner",
    "article",
    "numeral",
    "conjunction",
    "coordinating conjunction",
    "subordinating conjunction",
    "particle",
    "interjection",
    "auxiliary",
    "modal verb",
    "classifier",
    "other",
}
POS_ALIAS_TO_ENGLISH = {
    "zelfstandig naamwoord": "noun",
    "znw": "noun",
    "bijvoeglijk naamwoord": "adjective",
    "werkwoord": "verb",
    "bijwoord": "adverb",
    "voorzetsel": "preposition",
    "lidwoord": "article",
    "voornaamwoord": "pronoun",
}


def get_language_capabilities(session: Session, language_code: str) -> tuple[bool, bool]:
    """Return language capability flags for gender and multiple definite articles."""
    language = session.get(Language, language_code.lower())
    if language is None:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Invalid language code: {language_code}",
        )
    return (language.has_gender, language.has_multiple_articles)


def _normalize_entry_kind(value: Any) -> str:
    if not isinstance(value, str) or not value.strip():
        raise ValueError("entry_kind must be a non-empty string")
    entry_kind = value.strip().lower()
    if entry_kind not in ALLOWED_ENTRY_KINDS:
        raise ValueError(f"entry_kind must be one of {sorted(ALLOWED_ENTRY_KINDS)}")
    return entry_kind


def _normalize_optional_string(value: Any, field_name: str) -> Optional[str]:
    if value is None:
        return None
    if not isinstance(value, str):
        raise ValueError(f"{field_name} must be a string or null")
    normalized = value.strip()
    return normalized or None


def _normalize_pos_english(value: Any, lang_suffix: str = "") -> str:
    pos = _normalize_optional_string(value, "lemma_word.pos")
    if not pos:
        raise ValueError(f"lemma_word.pos is required for word entry_kind{lang_suffix}")
    normalized = pos.lower()
    normalized = POS_ALIAS_TO_ENGLISH.get(normalized, normalized)
    if normalized not in ALLOWED_POS_ENGLISH:
        raise ValueError(
            "lemma_word.pos must be an English lowercase POS label "
            f"from {sorted(ALLOWED_POS_ENGLISH)}{lang_suffix}"
        )
    return normalized


def _strip_leading_article_from_word_text(
    text: str,
    article: Optional[str],
) -> str:
    """Remove leading article from a headword candidate.

    For word entries we store the canonical headword in script text, while
    the article belongs in lemma_word.article.
    """
    if not isinstance(text, str):
        return text
    normalized_text = text.strip()
    normalized_article = (article or "").strip().lower()
    if not normalized_text or not normalized_article:
        return normalized_text
    lower_text = normalized_text.lower()
    if lower_text == normalized_article:
        return normalized_text
    article_prefix = f"{normalized_article} "
    if lower_text.startswith(article_prefix):
        stripped = normalized_text[len(article_prefix):].strip()
        if stripped:
            return ensure_capitalized(stripped)
    return ensure_capitalized(normalized_text)


def _sanitize_word_script_texts(
    script_texts: Dict[str, str],
    entry_kind: str,
    lemma_word_data: Optional[Dict[str, Any]],
) -> Dict[str, str]:
    """Ensure word translations don't include leading article tokens."""
    if entry_kind != LemmaEntryKind.WORD.value or not isinstance(lemma_word_data, dict):
        return script_texts
    article = lemma_word_data.get("article")
    if not isinstance(article, str) or not article.strip():
        return script_texts

    sanitized: Dict[str, str] = {}
    for script_code, text in script_texts.items():
        sanitized[script_code] = _strip_leading_article_from_word_text(text, article)
    return sanitized


def _sync_lemma_word(
    session: Session,
    lemma_id: int,
    entry_kind: str,
    lemma_word_data: Optional[Dict[str, Any]],
) -> None:
    existing_word = session.get(LemmaWord, lemma_id)
    if entry_kind != LemmaEntryKind.WORD.value:
        if existing_word is not None:
            session.delete(existing_word)
        return

    if lemma_word_data is None:
        return

    if existing_word is None:
        existing_word = LemmaWord(lemma_id=lemma_id)
    existing_word.pos = _normalize_pos_english(lemma_word_data.get("pos"))
    gender_value = lemma_word_data.get("gender")
    if isinstance(gender_value, str):
        gender_value = gender_value.strip().lower() or None
    existing_word.gender = LemmaGender(gender_value) if gender_value is not None else None
    existing_word.article = lemma_word_data.get("article")
    existing_word.example_sentence = lemma_word_data.get("example_sentence")
    session.add(existing_word)


def validate_llm_lemma_data(
    llm_data: Any,
    language_code: Optional[str] = None,
    has_gender: Optional[bool] = None,
    has_multiple_articles: Optional[bool] = None,
) -> Dict[str, Any]:
    """
    Validate LLM output for lemma generation.
    
    Args:
        llm_data: The LLM output data (should be a dict)
        language_code: Optional language code for error messages
        
    Returns:
        Validated LLM data as dict
        
    Raises:
        ValueError: If validation fails
    """
    lang_suffix = f" for {language_code}" if language_code else ""
    
    # Validate required fields
    if not isinstance(llm_data, dict):
        raise ValueError(f"LLM output must be a JSON object{lang_suffix}")
    
    required_fields = ['description', 'entry_kind']
    for field in required_fields:
        if field not in llm_data or not llm_data[field]:
            raise ValueError(f"Missing or empty required field: {field}{lang_suffix}")

    has_scripts = isinstance(llm_data.get("scripts"), (list, dict))
    if not has_scripts:
        raise ValueError(f"Missing scripts payload{lang_suffix}")

    entry_kind = _normalize_entry_kind(llm_data.get("entry_kind"))
    llm_data["entry_kind"] = entry_kind

    lemma_word_payload = llm_data.get("lemma_word")
    if entry_kind == LemmaEntryKind.WORD.value:
        if not isinstance(lemma_word_payload, dict):
            raise ValueError(f"Missing lemma_word object for word entry_kind{lang_suffix}")
        pos = _normalize_pos_english(lemma_word_payload.get("pos"), lang_suffix=lang_suffix)
        gender = None
        if has_gender is not False:
            gender = _normalize_optional_string(lemma_word_payload.get("gender"), "lemma_word.gender")
            if gender is not None:
                gender = gender.lower()
                if gender not in ALLOWED_GENDERS:
                    raise ValueError(f"lemma_word.gender must be one of {sorted(ALLOWED_GENDERS)}{lang_suffix}")
        # Keep article normalization even when language capability flags are missing
        # or stale, so downstream headword sanitization can still strip prefixes
        # such as "het/de/le/la" from script text.
        article = _normalize_optional_string(lemma_word_payload.get("article"), "lemma_word.article")
        article = article.lower() if article else None
        example_sentence = _normalize_optional_string(
            lemma_word_payload.get("example_sentence"),
            "lemma_word.example_sentence",
        )
        llm_data["lemma_word"] = {
            "pos": pos,
            "gender": gender,
            "article": article,
            "example_sentence": example_sentence,
        }
    else:
        if lemma_word_payload not in (None, {}):
            logger.info("Ignoring lemma_word payload for non-word entry_kind%s", lang_suffix)
        llm_data["lemma_word"] = None
    
    return llm_data


def create_or_update_lemma_from_llm_data(
    session: Session,
    concept_id: int,
    language_code: str,
    llm_data: Dict[str, Any],
    replace_existing: bool = True,
    updated_by_user_id: Optional[int] = None,
    schedule_grammar_breakdown_prefill_enabled: bool = True,
) -> Lemma:
    """
    Create or update a lemma from LLM-generated data.
    
    Args:
        session: Database session
        concept_id: The concept ID
        language_code: The language code
        llm_data: Validated LLM output data
        replace_existing: If True, delete existing lemmas before creating new one
        
    Returns:
        The created or updated Lemma
        
    Raises:
        HTTPException: If concept not found or database error occurs
        IntegrityError: If unique constraint violation occurs
    """
    # Defensive re-validation so callers that skipped validation still normalize payload.
    has_gender, has_multiple_articles = get_language_capabilities(session, language_code)
    llm_data = validate_llm_lemma_data(
        llm_data,
        language_code=language_code,
        has_gender=has_gender,
        has_multiple_articles=has_multiple_articles,
    )

    # Verify concept exists
    concept = session.get(Concept, concept_id)
    if not concept:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Concept with id {concept_id} not found"
        )
    touch_user_id = updated_by_user_id if updated_by_user_id is not None else concept.user_id
    
    script_texts, default_script_code = validate_and_collect_script_texts(
        session=session,
        language_code=language_code,
        llm_data=llm_data,
    )
    script_texts = _sanitize_word_script_texts(
        script_texts=script_texts,
        entry_kind=llm_data["entry_kind"],
        lemma_word_data=llm_data.get("lemma_word"),
    )
    default_term = normalize_lemma_term(script_texts[default_script_code])
    
    # For concepts with topics (via ConceptTopic), we can only have one lemma per language
    # So we should UPDATE the existing lemma instead of deleting and inserting
    from app.models.concept_topic import ConceptTopic
    concept_topics = session.exec(
        select(ConceptTopic).where(ConceptTopic.concept_id == concept_id)
    ).all()
    has_topics = len(concept_topics) > 0
    
    if has_topics:
        # Find existing lemma for this concept and language (regardless of term)
        existing_lemma = session.exec(
            select(Lemma).where(
                Lemma.concept_id == concept_id,
                Lemma.language_code == language_code
            )
        ).first()
        
        if existing_lemma:
            # Update existing lemma with new data
            existing_lemma.ipa = llm_data.get('ipa')
            existing_lemma.description = llm_data.get('description')
            existing_lemma.entry_kind = LemmaEntryKind(llm_data["entry_kind"])
            existing_lemma.status = "active"
            existing_lemma.source = "llm"
            existing_lemma.updated_at = datetime.utcnow()
            existing_lemma.updated_by_user_id = touch_user_id
            
            try:
                delete_all_breakdowns_for_lemma(session, existing_lemma.id)
                session.add(existing_lemma)
                upsert_lemma_scripts(session, existing_lemma.id, script_texts)
                _sync_lemma_word(
                    session=session,
                    lemma_id=existing_lemma.id,
                    entry_kind=llm_data["entry_kind"],
                    lemma_word_data=llm_data.get("lemma_word"),
                )
                session.commit()
                session.refresh(existing_lemma)
                topic_ids = [ct.topic_id for ct in concept_topics]
                logger.info("Lemma updated for concept %d, language %s (topic_ids: %s)", 
                           concept_id, language_code, topic_ids)
                if schedule_grammar_breakdown_prefill_enabled:
                    _schedule_grammar_breakdown_prefill_after_commit(existing_lemma.id)
                return existing_lemma
            except Exception as e:
                session.rollback()
                logger.error("Failed to update lemma: %s", str(e))
                raise HTTPException(
                    status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                    detail=f"Failed to update lemma: {str(e)}"
                ) from e
        else:
            # No existing lemma, create new one
            lemma = Lemma(
                concept_id=concept_id,
                language_code=language_code,
                ipa=llm_data.get('ipa'),
                description=llm_data.get('description'),
                entry_kind=LemmaEntryKind(llm_data["entry_kind"]),
                status="active",
                source="llm",
                updated_by_user_id=touch_user_id,
            )

            try:
                session.add(lemma)
                session.flush()
                upsert_lemma_scripts(session, lemma.id, script_texts)
                _sync_lemma_word(
                    session=session,
                    lemma_id=lemma.id,
                    entry_kind=llm_data["entry_kind"],
                    lemma_word_data=llm_data.get("lemma_word"),
                )
                session.commit()
                session.refresh(lemma)
                topic_ids = [ct.topic_id for ct in concept_topics]
                logger.info("Lemma created for concept %d, language %s (topic_ids: %s)",
                           concept_id, language_code, topic_ids)
                if schedule_grammar_breakdown_prefill_enabled:
                    _schedule_grammar_breakdown_prefill_after_commit(lemma.id)
                return lemma
            except Exception as e:
                session.rollback()
                logger.error("Failed to create lemma: %s", str(e))
                raise HTTPException(
                    status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                    detail=f"Failed to create lemma: {str(e)}"
                ) from e
    
    # For concepts without topic_id, use the original logic (delete and insert)
    # Delete existing lemmas if replace_existing is True
    if replace_existing:
        if default_term:
            # Check for existing lemmas with same concept_id, language_code, and term (case-insensitive)
            default_text_subquery = build_default_script_text_subquery([language_code])
            existing_lemmas = session.exec(
                select(Lemma)
                .join(default_text_subquery, default_text_subquery.c.lemma_id == Lemma.id)
                .where(
                    Lemma.concept_id == concept_id,
                    Lemma.language_code == language_code,
                    func.lower(func.trim(default_text_subquery.c.default_text)) == default_term.lower(),
                )
            ).all()
        else:
            # If no term, check by concept_id and language_code only
            existing_lemmas = session.exec(
                select(Lemma).where(
                    Lemma.concept_id == concept_id,
                    Lemma.language_code == language_code
                )
            ).all()
        
        for existing_lemma in existing_lemmas:
            if existing_lemma.id is not None:
                delete_all_breakdowns_for_lemma(session, existing_lemma.id)
            session.delete(existing_lemma)
        if existing_lemmas:
            session.flush()
    
    # Create new lemma
    lemma = Lemma(
        concept_id=concept_id,
        language_code=language_code,
        ipa=llm_data.get('ipa'),
        description=llm_data.get('description'),
        entry_kind=LemmaEntryKind(llm_data["entry_kind"]),
        status="active",
        source="llm",
        updated_by_user_id=touch_user_id,
    )
    
    try:
        session.add(lemma)
        session.flush()
        upsert_lemma_scripts(session, lemma.id, script_texts)
        _sync_lemma_word(
            session=session,
            lemma_id=lemma.id,
            entry_kind=llm_data["entry_kind"],
            lemma_word_data=llm_data.get("lemma_word"),
        )
        session.commit()
        session.refresh(lemma)
        logger.info("Lemma created/updated for concept %d, language %s", concept_id, language_code)
        if schedule_grammar_breakdown_prefill_enabled:
            _schedule_grammar_breakdown_prefill_after_commit(lemma.id)
        return lemma
    except IntegrityError as e:
        session.rollback()
        logger.error("Database integrity error: %s", str(e))
        error_str = str(e).lower()
        if "uq_lemma_concept_language_term" in str(e) or "unique constraint" in error_str:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="A lemma with the same concept_id, language_code, and default script text already exists"
            ) from e
        if "only one lemma per language" in error_str or "check_lemma_uniqueness_for_topics" in error_str:
            # This should not happen with our new logic, but handle it gracefully
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="Only one lemma per language is allowed for concepts with topics"
            ) from e
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Database integrity error: {str(e)}"
        ) from e
    except Exception as e:
        session.rollback()
        logger.error("Failed to save lemma: %s", str(e))
        error_str = str(e).lower()
        if "only one lemma per language" in error_str or "check_lemma_uniqueness_for_topics" in error_str:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="Only one lemma per language is allowed for concepts with topics"
            ) from e
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to save lemma: {str(e)}"
        ) from e


def validate_language_codes(session: Session, language_codes: List[str]) -> List[Language]:
    """
    Validate that all language codes exist in the database.
    
    Args:
        session: Database session
        language_codes: List of language codes to validate (will be lowercased)
        
    Returns:
        List of Language objects for valid codes
        
    Raises:
        HTTPException: If any language codes are invalid
    """
    normalized_codes = [lang.lower() for lang in language_codes]
    languages_list = list(session.exec(
        select(Language).where(Language.code.in_(normalized_codes))  # type: ignore[attr-defined]
    ).all())
    
    found_codes = {lang.code.lower() for lang in languages_list}
    missing_codes = set(normalized_codes) - found_codes
    
    if missing_codes:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Invalid language codes: {', '.join(sorted(missing_codes))}"
        )
    
    return languages_list


def find_concept_by_term(
    session: Session,
    term: str,
    user_id: Optional[int] = None
) -> Optional[Concept]:
    """
    Find an existing concept by term (case-insensitive exact match).
    
    Priority:
    1. Concepts with matching user_id (if provided)
    2. Concepts with description
    3. Any matching concept
    
    Args:
        session: Database session
        term: The term to search for (will be stripped and lowercased)
        user_id: Optional user ID to prioritize
        
    Returns:
        Concept if found, None otherwise
    """
    term_stripped = term.strip()
    if not term_stripped:
        return None
    
    # Find all matching concepts (case-insensitive)
    all_matching_concepts = session.exec(
        select(Concept).where(
            func.lower(Concept.term) == term_stripped.lower()  # type: ignore[attr-defined]
        ).order_by(Concept.created_at.desc())  # type: ignore[attr-defined]
    ).all()
    
    if not all_matching_concepts:
        return None
    
    # Prioritize concepts: user_id match first, then concepts with description
    concept = None
    
    # First priority: concepts with matching user_id
    if user_id is not None:
        user_matched = [c for c in all_matching_concepts if c.user_id == user_id]
        if user_matched:
            # Among user-matched concepts, prefer those with description
            with_description = [c for c in user_matched if c.description and c.description.strip()]
            concept = with_description[0] if with_description else user_matched[0]
    
    # Second priority: concepts with description (if no user_id match or user_id not provided)
    if concept is None:
        with_description = [c for c in all_matching_concepts if c.description and c.description.strip()]
        if with_description:
            concept = with_description[0]
    
    # Third priority: any matching concept
    if concept is None:
        concept = all_matching_concepts[0]
    
    return concept

