"""
Course endpoints: the board of theory cards, one card, the sound of its examples, a review set.
"""
import random
from datetime import datetime

from fastapi import APIRouter, Depends, HTTPException, status
from sqlmodel import Session

from app.core.database import get_session
from app.core.exceptions import ValidationError
from app.core.security import get_current_user
from app.models.models import User
from app.schemas.course import (
    CourseBoardResponse,
    CourseReviewRequest,
    CourseStatusResponse,
    ExampleAudioResponse,
    TheoryCardResponse,
)
from app.services.audio_service import language_has_tts_support
from app.services.course_service import example_audio, read, reset

router = APIRouter(prefix="/course", tags=["course"])


@router.get("", response_model=CourseBoardResponse)
def get_board(
    native_language: str,
    learning_language: str,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    return read.board(
        session, user_id=current_user.id, native=native_language, learning=learning_language,
        now=datetime.utcnow(),
    )


@router.get("/status", response_model=CourseStatusResponse)
def get_status(
    native_language: str,
    learning_language: str,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Whether the pair has a course for the learner (20+ written cards); read only, unlike ``GET /course``,
    which pins a new learner's generation. The app shows its Vocabulary | Theory switch on it."""
    return CourseStatusResponse(
        has_course=read.has_course(
            session, user_id=current_user.id, native=native_language, learning=learning_language
        )
    )


@router.get("/cards/{card_id}", response_model=TheoryCardResponse)
def get_card(
    card_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    response = read.card_for_user(
        session, user_id=current_user.id, card_id=card_id, rng=random.Random()
    )
    if response is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Card not found")
    return response


@router.post("/cards/{card_id}/examples/{index}/audio", response_model=ExampleAudioResponse)
def get_example_audio(
    card_id: int,
    index: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """The clip of the card's example ``index`` (its stored text only), made on first ask."""
    found = read.visible_card(session, user_id=current_user.id, card_id=card_id)
    if found is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Card not found")
    card, content = found
    if not 0 <= index < len(content.examples):
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Example not found")
    language = card.learning_language_code
    if not language_has_tts_support(language):
        raise HTTPException(status.HTTP_422_UNPROCESSABLE_CONTENT, f"TTS is not supported for language: {language}")
    try:
        clip = example_audio.ensure_clip(session, language, content.examples[index].text)
    except ValidationError as exc:
        raise HTTPException(status.HTTP_422_UNPROCESSABLE_CONTENT, str(exc)) from exc
    session.commit()
    return ExampleAudioResponse(url=example_audio.clip_url(clip) or clip.asset_path)


@router.post("/review", response_model=list[TheoryCardResponse])
def review(
    request: CourseReviewRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    return read.review_cards(
        session, user_id=current_user.id, request=request, now=datetime.utcnow(), rng=random.Random()
    )


@router.delete("/progress", status_code=status.HTTP_204_NO_CONTENT)
def reset_progress(
    native_language: str,
    learning_language: str,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Start the user's Course over for the pair: deck, bins, practice stops and generation pin."""
    reset.reset_progress(
        session, user_id=current_user.id, native=native_language, learning=learning_language
    )
