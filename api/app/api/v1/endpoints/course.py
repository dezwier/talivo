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
from app.models.models import TheoryCard, User
from app.schemas.course import (
    CourseBoardResponse,
    CourseReviewRequest,
    CourseStatusResponse,
    ExampleAudioResponse,
    TheoryCardContent,
    TheoryCardResponse,
)
from app.services.audio_service import language_has_tts_support
from app.services.course_service import example_audio, pin, read, reset
from app.services.pack_access import PREMIUM_REQUIRED

router = APIRouter(prefix="/course", tags=["course"])


def _open_card(session: Session, user: User, card_id: int) -> tuple[TheoryCard, TheoryCardContent]:
    """The card with its content; 404 when the user has no such card, 403 when it needs Premium."""
    found = read.visible_card(session, user_id=user.id, card_id=card_id)
    if found is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Card not found")
    if read.is_locked_card(session, user=user, card=found[0]):
        raise HTTPException(status.HTTP_403_FORBIDDEN, PREMIUM_REQUIRED)
    return found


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
    """Whether the pair has a course for the learner (20+ written cards), and the newer generation they
    may start; read only, unlike ``GET /course``, which pins a new learner's generation. The app shows
    its Vocabulary | Theory switch and its "new course" message on it."""
    return CourseStatusResponse(
        has_course=read.has_course(
            session, user_id=current_user.id, native=native_language, learning=learning_language
        ),
        new_generation=pin.new_generation(
            session, user_id=current_user.id, native=native_language, learning=learning_language
        ),
    )


@router.get("/cards/{card_id}", response_model=TheoryCardResponse)
def get_card(
    card_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    card, content = _open_card(session, current_user, card_id)
    return read.card_response(
        session, user_id=current_user.id, card=card, content=content, rng=random.Random()
    )


@router.post("/cards/{card_id}/examples/{index}/audio", response_model=ExampleAudioResponse)
def get_example_audio(
    card_id: int,
    index: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """The clip of the card's example ``index`` (its stored text only), made on first ask."""
    card, content = _open_card(session, current_user, card_id)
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
    start_new: bool = False,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Start the user's Course over for the pair: deck, bins and practice stops go, and the
    newer generation starts when one is ready. ``start_new``: only then (else 409, nothing changes)."""
    try:
        reset.reset_progress(
            session, user_id=current_user.id, native=native_language, learning=learning_language,
            start_new=start_new,
        )
    except reset.NoNewCourse as exc:
        raise HTTPException(status.HTTP_409_CONFLICT, "No new course is ready") from exc
