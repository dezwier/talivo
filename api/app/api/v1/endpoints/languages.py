from fastapi import APIRouter, Depends
from sqlmodel import Session, select

from app.core.database import get_session
from app.models.models import Language, LanguageScript, Script
from app.schemas.language import (
    LanguageResponse,
    LanguageScriptResponse,
    LanguageScriptsResponse,
    LanguagesResponse,
)
from app.services.audio_service import language_has_tts_support
from app.services.language_availability_service import get_enabled_language_codes

router = APIRouter(prefix="/languages", tags=["languages"])


@router.get("", response_model=LanguagesResponse)
def get_languages(
    session: Session = Depends(get_session)
):
    """Get all available languages."""
    languages = session.exec(select(Language)).all()
    enabled = get_enabled_language_codes(session)
    languages = [lang for lang in languages if lang.code in enabled]
    return LanguagesResponse(
        languages=[
            LanguageResponse(
                code=lang.code,
                name=lang.name,
                has_gender=lang.has_gender,
                has_multiple_articles=lang.has_multiple_articles,
                has_tts=language_has_tts_support(lang.code),
                category=lang.category,
                variant_group=lang.variant_group,
            )
            for lang in languages
        ]
    )


@router.get("/{language_code}/scripts", response_model=LanguageScriptsResponse)
def get_language_scripts(
    language_code: str,
    session: Session = Depends(get_session),
):
    """Get configured scripts for a language, ordered by learning_order."""
    rows = session.exec(
        select(LanguageScript, Script)
        .join(Script, Script.id == LanguageScript.script_id)
        .where(
            LanguageScript.language_code == language_code.lower(),
            Script.show_in_app == True,  # noqa: E712
        )
        .order_by(LanguageScript.learning_order)
    ).all()
    return LanguageScriptsResponse(
        scripts=[
            LanguageScriptResponse(
                script_id=script.id,
                script_code=script.code,
                script_name=script.name,
                learning_font_size=float(script.learning_font_size),
                is_default=link.is_default,
                learning_order=link.learning_order,
            )
            for link, script in rows
            if script.id is not None
        ]
    )

