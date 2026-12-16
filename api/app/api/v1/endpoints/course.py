"""
Course endpoints: the board of theory cards, one card, a review set.
"""
import random
from datetime import datetime

from fastapi import APIRouter, Depends, HTTPException, status
from sqlmodel import Session

from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import TheoryCard, User
from app.schemas.course import CourseBoardResponse, CourseReviewRequest, TheoryCardResponse
from app.services.course_service import read
from app.services.course_service.pin import course_generation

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


@router.get("/cards/{card_id}", response_model=TheoryCardResponse)
def get_card(
    card_id: int,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    card = session.get(TheoryCard, card_id)
    if card is None or card.content is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Card not found")
    generation = course_generation(
        session, user_id=current_user.id, native=card.native_language_code,
        learning=card.learning_language_code,
    )
    if generation != card.generation:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Card not found")
    return read.card_response(session, user_id=current_user.id, card=card, rng=random.Random())


@router.post("/review", response_model=list[TheoryCardResponse])
def review(
    request: CourseReviewRequest,
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    return read.review_cards(
        session, user_id=current_user.id, request=request, now=datetime.utcnow(), rng=random.Random()
    )
