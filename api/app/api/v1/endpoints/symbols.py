"""
Symbols endpoints: the board of a language's script characters, the sound of one, a reset.
"""
from fastapi import APIRouter, Depends, HTTPException, status
from sqlmodel import Session

from app.core.database import get_session
from app.core.exceptions import ValidationError
from app.core.security import get_current_user
from app.models.models import User
from app.schemas.symbols import (
    SymbolAudioRequest,
    SymbolAudioResponse,
    SymbolBoardResponse,
    SymbolStatusResponse,
)
from app.services.audio_service import language_has_tts_support
from app.services.symbol_service import audio, content, read, reset

router = APIRouter(prefix="/symbols", tags=["symbols"])


@router.get("", response_model=SymbolBoardResponse)
def get_board(
    learning_language: str,
    native_language: str,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """The language's decks, groups and symbols with the learner's Leitner state."""
    found = read.board(session, current_user.id, learning_language, native_language)
    if found is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "No symbols for this language")
    return found


@router.get("/status", response_model=SymbolStatusResponse)
def get_status(
    learning_language: str,
    current_user: User = Depends(get_current_user),
):
    """Whether the language has symbols to learn; the app shows its Symbols switch on it."""
    return SymbolStatusResponse(has_symbols=content.has_symbols(learning_language))


@router.post("/audio", response_model=SymbolAudioResponse)
def get_symbol_audio(
    request: SymbolAudioRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """The clip of one symbol (its stored character only), made on first ask."""
    text = audio.spoken_text(request.learning_language, request.key)
    if text is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Symbol has no audio")
    language = request.learning_language.strip().lower()
    if not language_has_tts_support(language):
        raise HTTPException(status.HTTP_422_UNPROCESSABLE_CONTENT, f"TTS is not supported for language: {language}")
    try:
        url = audio.clip_url(session, language, text)
    except ValidationError as exc:
        raise HTTPException(status.HTTP_422_UNPROCESSABLE_CONTENT, str(exc)) from exc
    session.commit()
    return SymbolAudioResponse(url=url)


@router.delete("/progress", status_code=status.HTTP_204_NO_CONTENT)
def reset_progress(
    learning_language: str,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Start the learner's symbols of the language over: deck and bins go."""
    reset.reset_progress(session, user_id=current_user.id, language=learning_language)
