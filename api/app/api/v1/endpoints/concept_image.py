"""
Endpoint for generating images for concepts.
"""
import asyncio
from fastapi import (
    APIRouter,
    Depends,
    Header,
    HTTPException,
    status,
    UploadFile,
    File,
    Form,
)
from typing import List, Optional
from fastapi.responses import FileResponse
from sqlmodel import Session
import logging
from datetime import datetime, timezone

from app.core.database import get_session
from app.core.config import settings
from app.core.security import get_current_user, get_current_user_optional
from app.models.models import User
from app.schemas.concept import GenerateImagePreviewRequest
from app.schemas.concept_image import AiImageCaptionDailyQuotaResponse
from app.services.concept_service import (
    get_daily_ai_image_caption_count,
    get_daily_ai_image_caption_limit,
    log_ai_image_caption_for_quota,
    user_can_edit_concept,
)
from app.services.llm_service import call_gemini_image_caption
from app.services.subscription_service import is_user_subscriber
from app.services.image_service import (
    process_uploaded_image,
    resize_image_for_caption,
    save_concept_image,
    get_concept_image_path,
    build_image_prompt,
    generate_image_with_gemini,
    extract_exif_photo_date,
)
from app.services.concept_service import get_concept_by_id

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/concept-image", tags=["concept-image"])


def _is_admin(user: User) -> bool:
    return getattr(user, "is_admin", False)


def _authorize_concept_image_mutation(
    *,
    session: Session,
    concept_id: int,
    current_user: Optional[User],
    assets_publish_key: Optional[str],
) -> Optional[User]:
    """Allow mutation for concept editors, or worker publish with dedicated secret.

    The mobile client API key alone is not sufficient — anyone with the app
    binary can present it. Worker→web publish must send ``X-Assets-Publish-Key``.
    """
    if current_user is not None:
        if not user_can_edit_concept(session, concept_id, current_user.id):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Not authorized to modify this concept's image",
            )
        return current_user

    expected = (getattr(settings, "assets_publish_secret", "") or "").strip()
    provided = (assets_publish_key or "").strip()
    if expected and provided and provided == expected:
        return None

    raise HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Authentication required",
        headers={"WWW-Authenticate": "Bearer"},
    )


def _enforce_ai_image_caption_quota(
    session: Session, user: User, units: int = 1
) -> bool:
    """
    Enforce daily AI image/caption quota. Returns True when user is admin (skip logging).
    Raises HTTP 403 when limit is exceeded.
    """
    if _is_admin(user):
        return True
    is_sub = is_user_subscriber(session, user.id)
    limit = get_daily_ai_image_caption_limit(is_sub)
    if limit <= 0:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="AI image & caption requires Premium.",
        )
    used_today = get_daily_ai_image_caption_count(
        session, user.id, timezone_str=user.timezone
    )
    if used_today + units > limit:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail=(
                f"Daily limit reached ({limit} per day). "
                "Resets at midnight in your timezone."
            ),
        )
    return False


@router.get("/daily-quota", response_model=AiImageCaptionDailyQuotaResponse)
async def get_ai_image_caption_daily_quota(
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
    current_user: Optional[User] = Depends(get_current_user_optional),
    x_assets_publish_key: Optional[str] = Header(None, alias="X-Assets-Publish-Key"),
):
    """
    Upload an image file for a specific concept ID (path parameter version).

    Requires a concept editor JWT, or worker publish via ``X-Assets-Publish-Key``.
    """
    # Verify concept exists
    concept = get_concept_by_id(session, concept_id)
    if not concept:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Concept with ID {concept_id} not found"
        )

    actor = _authorize_concept_image_mutation(
        session=session,
        concept_id=concept_id,
        current_user=current_user,
        assets_publish_key=x_assets_publish_key,
    )

    # Read the file content
    file_content = await file.read()
    
    # Extract EXIF photo date from original file (before processing strips it)
    photo_created_at = extract_exif_photo_date(file_content)
    
    # Process the uploaded image
    image_bytes = process_uploaded_image(file_content)
    
    # Save image for concept (path is concept_id.jpg; no DB URL stored)
    image_path = save_concept_image(concept_id, image_bytes)
    image_filename = image_path.name
    # Update concept EXIF photo date when present
    if photo_created_at is not None:
        concept.photo_created_at = photo_created_at
        concept.updated_at = datetime.now(timezone.utc)
        if actor is not None:
            concept.updated_by_user_id = actor.id
        session.add(concept)
        session.commit()
        session.refresh(concept)
    
    # Return the image file
    return FileResponse(
        path=str(image_path),
        media_type="image/jpeg",
        filename=image_filename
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
    is_admin = _enforce_ai_image_caption_quota(session, current_user, units=1)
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
    
    # Generate the image using Gemini (run in thread pool so it doesn't block other requests)
    image_bytes = None
    try:
        if settings.google_gemini_api_key:
            image_bytes, _usage = await asyncio.to_thread(generate_image_with_gemini, prompt)
        else:
            raise HTTPException(
                status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                detail="No image generation API key configured. Please set GOOGLE_GEMINI_API_KEY environment variable."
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

    if not is_admin:
        log_ai_image_caption_for_quota(session, current_user.id)
        session.commit()

    # Return the image bytes directly
    from fastapi.responses import Response as FastAPIResponse
    return FastAPIResponse(
        content=image_bytes,
        media_type="image/jpeg",
        headers={"Content-Disposition": "inline; filename=generated-image.jpg"}
    )


# Max image size for caption generation (10 MB)
GENERATE_CAPTION_MAX_BYTES = 10 * 1024 * 1024

# Max number of images in batch caption request (align with max selection cards)
GENERATE_CAPTIONS_MAX_FILES = 20

# Allowed MIME types for caption generation
CAPTION_MIME_TYPES = {"image/jpeg", "image/png", "image/webp"}


def _mime_type_from_filename(filename: str) -> str:
    """Infer MIME type from filename extension. Defaults to image/jpeg."""
    if not filename:
        return "image/jpeg"
    lower = filename.lower()
    if lower.endswith(".png"):
        return "image/png"
    if lower.endswith(".webp"):
        return "image/webp"
    return "image/jpeg"


@router.post("/generate-caption")
async def generate_caption_from_image(
    file: UploadFile = File(...),
    context_prompt: str = Form(...),
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """
    Generate a short caption for an image using Gemini.
    Daily quota applies (free: 0, subscriber: 10, admin: unlimited).
    """
    is_admin = _enforce_ai_image_caption_quota(session, current_user, units=1)
    content = await file.read()
    if len(content) > GENERATE_CAPTION_MAX_BYTES:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Image too large (max {GENERATE_CAPTION_MAX_BYTES // (1024*1024)} MB)",
        )
    try:
        # Resize in memory only (200x200) for faster Gemini; not saved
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
            call_gemini_image_caption,
            context_prompt,
            resized,
            "image/jpeg",
        )
    except Exception as e:
        logger.exception("Caption generation failed")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=str(e),
        ) from e
    if not is_admin:
        log_ai_image_caption_for_quota(session, current_user.id)
        session.commit()
    return {"caption": caption}


@router.post("/generate-captions")
async def generate_captions_from_images(
    files: List[UploadFile] = File(..., alias="files"),
    context_prompt: str = Form(...),
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """
    Generate captions for multiple images using Gemini (parallel).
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
    is_admin = _enforce_ai_image_caption_quota(
        session, current_user, units=len(files)
    )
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
                call_gemini_image_caption,
                context_prompt,
                resized,
                "image/jpeg",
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
    if not is_admin:
        log_ai_image_caption_for_quota(session, current_user.id, units=len(files))
        session.commit()
    return {"captions": list(captions)}


@router.delete("/{concept_id}")
async def delete_concept_images(
    concept_id: int,
    session: Session = Depends(get_session),
    current_user: User = Depends(get_current_user),
):
    """
    Delete the image for a specific concept.

    Requires an authenticated user with edit access to the concept.
    """
    # Verify concept exists
    concept = get_concept_by_id(session, concept_id)
    if not concept:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Concept with ID {concept_id} not found"
        )

    if not user_can_edit_concept(session, concept_id, current_user.id):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Not authorized to modify this concept's image",
        )

    # Delete image file if it exists (path is concept_id.jpg; no DB field to clear)
    image_path = get_concept_image_path(concept_id)
    deleted_files = 0
    if image_path.exists():
        try:
            image_path.unlink()
            deleted_files = 1
        except OSError as e:
            logger.warning("Failed to delete image file %s: %s", image_path, e)
    return {
        "success": True,
        "message": f"Deleted image for concept {concept_id}" if deleted_files else f"No image found for concept {concept_id}",
        "deleted_count": 1 if deleted_files else 0,
        "deleted_files": deleted_files
    }
