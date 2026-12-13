"""
Endpoint for generating images for concepts.
"""
import asyncio
import logging
from contextlib import asynccontextmanager
from datetime import datetime, timezone
from typing import AsyncIterator, List

from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile, status
from fastapi.responses import Response
from sqlmodel import Session, delete, select

from app.core.database import get_session
from app.core.security import get_current_user
from app.models.models import AiImageCaptionUsageLog, User
from app.schemas.concept import GenerateImagePreviewRequest
from app.schemas.concept_image import AiImageCaptionDailyQuotaResponse
from app.services.ai_model_service import current_model, model_order
from app.services.concept_service import (
    get_concept_by_id,
    get_daily_ai_image_caption_count,
    get_daily_ai_image_caption_limit,
    log_ai_image_caption_for_quota,
    user_can_edit_concept,
)
from app.services.image_service.service import (
    IMAGE_CONTENT_TYPE,
    IMAGE_SUFFIX,
    build_image_prompt,
    extract_exif_photo_date,
    generate_concept_image,
    get_concept_image_url,
    process_uploaded_image,
    resize_image_for_caption,
    save_concept_image,
)
from app.services.image_service.versions import delete_versions
from app.services.llm_service import caption_image
from app.services.subscription_service import is_user_subscriber

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/concept-image", tags=["concept-image"])


def _editable_concept(session: Session, concept_id: int, user: User):
    """The concept, when this user may change its image (the card's own edit rule); else 404 or 403.
    A card's image is shared by everyone who learns the card."""
    concept = get_concept_by_id(session, concept_id)
    if not concept:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"Concept with ID {concept_id} not found")
    if not user_can_edit_concept(session, concept_id, user.id):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="You cannot change this card's image")
    return concept


def _is_admin(user: User) -> bool:
    return getattr(user, "is_admin", False)


def _reserve_ai_units(session: Session, user: User, units: int) -> list[int]:
    """Take ``units`` of today's AI image/caption allowance before the work starts; the ids of
    the usage rows written (none for an admin). Raises HTTP 403 when the day's limit is reached.

    The user's row is locked while counting and writing, so requests sent together cannot all
    pass the check before any of them is counted.
    """
    if _is_admin(user):
        return []
    is_sub = is_user_subscriber(session, user.id)
    limit = get_daily_ai_image_caption_limit(is_sub)
    if limit <= 0:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="AI image & caption requires Premium.",
        )
    session.exec(select(User.id).where(User.id == user.id).with_for_update()).first()
    used_today = get_daily_ai_image_caption_count(
        session, user.id, timezone_str=user.timezone
    )
    if used_today + units > limit:
        session.rollback()
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail=(
                f"Daily limit reached ({limit} per day). "
                "Resets at midnight in your timezone."
            ),
        )
    rows = log_ai_image_caption_for_quota(session, user.id, units=units)
    session.commit()
    return [row.id for row in rows if row.id is not None]


@asynccontextmanager
async def _ai_units(session: Session, user: User, units: int = 1) -> AsyncIterator[None]:
    """Counts ``units`` against the daily AI image/caption quota for the work inside; a request
    that fails gives them back."""
    reserved = _reserve_ai_units(session, user, units)
    try:
        yield
    except BaseException:
        if reserved:
            session.rollback()
            session.exec(delete(AiImageCaptionUsageLog).where(AiImageCaptionUsageLog.id.in_(reserved)))  # type: ignore[attr-defined]
            session.commit()
        raise


@router.get("/daily-quota", response_model=AiImageCaptionDailyQuotaResponse)
def get_ai_image_caption_daily_quota(
    current_user: User = Depends(get_current_user),
    session: Session = Depends(get_session),
):
    """Daily AI image/caption quota. Free: 0/day, subscriber: 10/day, admin: unlimited."""
    used_today = get_daily_ai_image_caption_count(
        session, current_user.id, timezone_str=current_user.timezone
    )
    is_sub = is_user_subscriber(session, current_user.id)
    limit = get_daily_ai_image_caption_limit(is_sub, is_admin=_is_admin(current_user))
    return AiImageCaptionDailyQuotaResponse(
        used_today=used_today,
        limit=limit,
        remaining_today=max(0, limit - used_today),
        is_subscriber=is_sub,
    )


@router.post("/upload/{concept_id}")
async def upload_concept_image_with_id(
    concept_id: int,
    file: UploadFile = File(...),
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """
    Upload an image file for a specific concept ID (path parameter version).

    This is a convenience endpoint that accepts concept_id as a path parameter.

    Args:
        concept_id: The concept ID
        file: The image file to upload
        session: Database session

    Returns:
        The uploaded image file
    """
    concept = _editable_concept(session, concept_id, current_user)

    # Read the file content
    file_content = await file.read()

    # Extract EXIF photo date from original file (before processing strips it)
    photo_created_at = extract_exif_photo_date(file_content)

    # Process the uploaded image
    image_bytes = process_uploaded_image(file_content)

    # Stored as the current image model's version (an accepted AI preview, or the user's own
    # photo: see image_service/versions.py); other models' versions stay. save_concept_image
    # commits, so the CDN ?v= bust survives FastAPI's request-session rollback.
    model = current_model("image")
    save_concept_image(concept_id, image_bytes, session=session, model=model)
    session.refresh(concept)
    # Update concept EXIF photo date when present
    if photo_created_at is not None:
        concept.photo_created_at = photo_created_at
        concept.updated_at = datetime.now(timezone.utc)
        concept.updated_by_user_id = current_user.id
        session.add(concept)
        session.commit()
        session.refresh(concept)

    image_url = get_concept_image_url(concept_id, order=model_order("image", model))
    return Response(
        content=image_bytes,
        media_type=IMAGE_CONTENT_TYPE,
        headers={
            "Content-Disposition": f'inline; filename="{concept_id}{IMAGE_SUFFIX}"',
            **({"X-Image-Url": image_url} if image_url else {}),
        },
    )


@router.post("/generate-preview")
async def generate_image_preview(
    request: GenerateImagePreviewRequest,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """
    Generate an image preview without requiring a concept.
    Daily quota applies (free: 0, subscriber: 10, admin: unlimited).
    """
    async with _ai_units(session, current_user, units=1):
        # Validate term is not empty
        term = request.term.strip() if request.term else ""
        if not term:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Term is required"
            )

        # Build the prompt
        prompt = build_image_prompt(
            term=term,
            description=request.description,
            topic_description=request.topic_description
        )

        logger.info(f"Generating image preview for term '{term}' with prompt: {prompt[:200]}...")

        # Generate the image (in a thread pool so it doesn't block other requests)
        image_bytes = None
        try:
            image_bytes, _usage = await asyncio.to_thread(
                generate_concept_image, prompt, user_id=current_user.id
            )
        except HTTPException:
            raise
        except Exception as e:
            logger.error(f"Failed to generate image: {str(e)}")
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail=f"Failed to generate image: {str(e)}"
            )

        if not image_bytes:
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail="Image generation returned no data"
            )

    # Return the image bytes directly
    from fastapi.responses import Response as FastAPIResponse
    return FastAPIResponse(
        content=image_bytes,
        media_type=IMAGE_CONTENT_TYPE,
        headers={"Content-Disposition": f"inline; filename=generated-image{IMAGE_SUFFIX}"}
    )


# Max image size for caption generation (10 MB)
GENERATE_CAPTION_MAX_BYTES = 10 * 1024 * 1024

# Max number of images in batch caption request (align with max selection cards)
GENERATE_CAPTIONS_MAX_FILES = 20

# Allowed MIME types for caption generation
CAPTION_MIME_TYPES = {"image/jpeg", "image/png", "image/webp"}


@router.post("/generate-caption")
async def generate_caption_from_image(
    file: UploadFile = File(...),
    context_prompt: str = Form(...),
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """
    Generate a short caption for an image with the LLM.
    Daily quota applies (free: 0, subscriber: 10, admin: unlimited).
    """
    async with _ai_units(session, current_user, units=1):
        content = await file.read()
        if len(content) > GENERATE_CAPTION_MAX_BYTES:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Image too large (max {GENERATE_CAPTION_MAX_BYTES // (1024*1024)} MB)",
            )
        try:
            # Resize in memory only (200x200) for a faster LLM call; not saved
            resized = resize_image_for_caption(content)
        except HTTPException:
            raise
        except Exception as e:
            logger.exception("Image resize for caption failed")
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Invalid image: {str(e)}",
            ) from e
        try:
            caption = await asyncio.to_thread(
                caption_image, context_prompt, resized, user_id=current_user.id
            )
        except Exception as e:
            logger.exception("Caption generation failed")
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail=str(e),
            ) from e
    return {"caption": caption}


@router.post("/generate-captions")
async def generate_captions_from_images(
    files: List[UploadFile] = File(..., alias="files"),
    context_prompt: str = Form(...),
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """
    Generate captions for multiple images with the LLM (parallel).
    Daily quota applies; each image counts as one generation.
    """
    if len(files) == 0:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="At least one image file is required",
        )
    if len(files) > GENERATE_CAPTIONS_MAX_FILES:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Too many files (max {GENERATE_CAPTIONS_MAX_FILES})",
        )
    async with _ai_units(session, current_user, units=len(files)):
        contents = []
        for f in files:
            content = await f.read()
            if len(content) > GENERATE_CAPTION_MAX_BYTES:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail=f"Image too large (max {GENERATE_CAPTION_MAX_BYTES // (1024*1024)} MB)",
                )
            contents.append(content)
        resized_list = []
        try:
            for content in contents:
                resized = resize_image_for_caption(content)
                resized_list.append(resized)
        except HTTPException:
            raise
        except Exception as e:
            logger.exception("Image resize for caption failed")
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Invalid image: {str(e)}",
            ) from e
        try:
            tasks = [
                asyncio.to_thread(
                    caption_image, context_prompt, resized, user_id=current_user.id
                )
                for resized in resized_list
            ]
            captions = await asyncio.gather(*tasks)
        except Exception as e:
            logger.exception("Caption generation failed")
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail=str(e),
            ) from e
    return {"captions": list(captions)}


@router.delete("/{concept_id}")
def delete_concept_images(
    concept_id: int,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """
    Delete all images for a specific concept.

    This endpoint:
    1. Deletes all image records from the database for the concept
    2. Deletes the image files from the assets directory

    Args:
        concept_id: The concept ID
        session: Database session

    Returns:
        Dict with success status and message
    """
    _editable_concept(session, concept_id, current_user)

    # Every model's version: rows and files (R2 or disk).
    deleted = delete_versions(concept_id, session)
    return {
        "success": True,
        "message": f"Deleted image for concept {concept_id}" if deleted else f"No image found for concept {concept_id}",
        "deleted_count": 1 if deleted else 0,
        "deleted_files": 1 if deleted else 0
    }
