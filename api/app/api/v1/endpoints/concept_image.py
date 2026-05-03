"""
Endpoint for generating images for concepts.
"""
import asyncio
from fastapi import APIRouter, Depends, HTTPException, status, UploadFile, File, Form
from typing import List
from fastapi.responses import FileResponse
from sqlmodel import Session
from typing import Optional, Any
import logging
from datetime import datetime, timezone

from app.core.database import get_session
from app.core.config import settings
from app.core.dependencies import get_redis
from app.core.security import get_current_user, get_current_admin_user, get_current_user_optional
from app.models.models import User
from app.schemas.concept import GenerateImageRequest, GenerateImagePreviewRequest
from app.services.llm_service import call_gemini_image_caption
from app.services.image_service import (
    generate_concept_image_logic,
    process_uploaded_image,
    resize_image_for_caption,
    save_concept_image,
    get_concept_image_path,
    build_image_prompt,
    generate_image_with_gemini,
    extract_exif_photo_date,
)
from app.services.concept_service import get_concept_by_id
from app.services import job_queue as jq

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/concept-image", tags=["concept-image"])


@router.post("/generate")
async def generate_concept_image(
    request: GenerateImageRequest,
    session: Session = Depends(get_session),
    redis=Depends(get_redis),
    _current_admin_user: User = Depends(get_current_admin_user),
):
    """
    Generate an image for a concept.
    When REDIS_URL is set, enqueues the job and returns job_id (poll /concept-image/status/{job_id}).
    Otherwise runs synchronously and returns the image file.
    """
    if redis is not None:
        job_id = await jq.enqueue_image_job(
            redis,
            concept_id=request.concept_id,
            term=request.term,
            description=request.description,
            topic_id=request.topic_id,
            topic_description=request.topic_description,
        )
        if job_id:
            return {
                "job_id": job_id,
                "status": "pending",
                "message": "Image generation queued. Use GET /concept-image/status/{job_id} to check progress.",
            }
    try:
        image_path = generate_concept_image_logic(
            session=session,
            request=request,
        )
        image_filename = image_path.name
        return FileResponse(
            path=str(image_path),
            media_type="image/jpeg",
            filename=image_filename
        )
    except ValueError as e:
        error_message = str(e)
        if "not found" in error_message.lower():
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=error_message
            ) from e
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=error_message
        ) from e


@router.get("/status/{job_id}")
async def get_image_generation_status(
    job_id: str,
    redis=Depends(get_redis),
) -> dict[str, Any]:
    """
    Get the status of an image generation job.
    When completed, result contains image_url and concept_id.
    """
    if redis is None:
        raise HTTPException(
            status_code=status.HTTP_501_NOT_IMPLEMENTED,
            detail="Job status requires REDIS_URL (async image generation not enabled)",
        )
    job_status = await jq.get_job_status(redis, job_id)
    if not job_status:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Job {job_id} not found",
        )
    return job_status


@router.post("/upload")
async def upload_concept_image(
    file: UploadFile = File(...),
    concept_id: Optional[int] = Form(None),
    session: Session = Depends(get_session),
    current_user: Optional[User] = Depends(get_current_user_optional),
):
    """
    Upload an image file to overwrite an existing concept image.
    
    This endpoint:
    1. Accepts an image file upload
    2. Optionally accepts a concept_id as a form field
    3. If concept_id is provided, saves the image as {concept_id}.jpg and updates the database
    4. If concept_id is not provided, saves the file with its original name
    5. Crops to square and saves JPEG up to 1024px edge (phone-targeted; downscales large uploads; does not upscale)
    6. Returns the saved image file
    
    Args:
        file: The image file to upload
        concept_id: Optional concept ID (provided as form field)
        session: Database session
        
    Returns:
        The uploaded image file
    """
    try:
        # Read the file content
        file_content = await file.read()
        
        # Extract EXIF photo date from original file (before processing strips it)
        photo_created_at = extract_exif_photo_date(file_content)
        
        # Process the uploaded image
        image_bytes = process_uploaded_image(file_content)
        
        # Determine filename and path
        # If concept_id is provided, use it; otherwise use the original filename
        if concept_id:
            # Verify concept exists
            concept = get_concept_by_id(session, concept_id)
            if not concept:
                raise HTTPException(
                    status_code=status.HTTP_404_NOT_FOUND,
                    detail=f"Concept with ID {concept_id} not found"
                )
            
            # Save image for concept (path is concept_id.jpg; no DB URL stored)
            image_path = save_concept_image(concept_id, image_bytes)
            image_filename = image_path.name
            # Update concept EXIF photo date when present
            if photo_created_at is not None:
                concept.photo_created_at = photo_created_at
                concept.updated_at = datetime.now(timezone.utc)
                if current_user is not None:
                    concept.updated_by_user_id = current_user.id
                session.add(concept)
                session.commit()
        else:
            # Use original filename but ensure .jpg extension
            from pathlib import Path
            original_name = Path(file.filename).stem if file.filename else "uploaded"
            image_filename = f"{original_name}.jpg"
            from app.utils.assets_utils import ensure_assets_directory
            assets_dir = ensure_assets_directory()
            image_path = assets_dir / image_filename
            
            # Save the image
            try:
                with open(image_path, "wb") as f:
                    f.write(image_bytes)
                logger.info(f"Uploaded and saved image to {image_path}")
            except Exception as e:
                logger.error(f"Failed to save uploaded image to {image_path}: {str(e)}")
                raise HTTPException(
                    status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
                    detail=f"Failed to save image: {str(e)}"
                )
        
        # Return the image file
        return FileResponse(
            path=str(image_path),
            media_type="image/jpeg",
            filename=image_filename
        )
        
    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Failed to upload image: {str(e)}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to upload image: {str(e)}"
        )


@router.post("/upload/{concept_id}")
async def upload_concept_image_with_id(
    concept_id: int,
    file: UploadFile = File(...),
    session: Session = Depends(get_session),
    current_user: Optional[User] = Depends(get_current_user_optional),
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
    # Verify concept exists
    concept = get_concept_by_id(session, concept_id)
    if not concept:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Concept with ID {concept_id} not found"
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
        if current_user is not None:
            concept.updated_by_user_id = current_user.id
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
    _current_admin_user: User = Depends(get_current_admin_user),
):
    """
    Generate an image preview without requiring a concept.
    
    This endpoint:
    1. Takes the term, description (if present), and topic description
    2. Builds a prompt according to the specified format
    3. Generates an image using Gemini
    4. Returns the image bytes directly (does not save to database)
    
    Args:
        request: GenerateImagePreviewRequest with term, description, topic_description
        
    Returns:
        The generated image file as bytes
    """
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
            image_bytes = await asyncio.to_thread(generate_image_with_gemini, prompt)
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
    current_user: User = Depends(get_current_user),
):
    """
    Generate a short caption for an image using Gemini.

    Accepts a multipart request: context_prompt (form field) and file (image).
    The context prompt should describe the task (e.g. language, 8-12 words, topic context).
    Returns JSON: { "caption": "<generated text>" }.
    """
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
    return {"caption": caption}


@router.post("/generate-captions")
async def generate_captions_from_images(
    files: List[UploadFile] = File(..., alias="files"),
    context_prompt: str = Form(...),
    current_user: User = Depends(get_current_user),
):
    """
    Generate captions for multiple images using Gemini (parallel).

    Multipart: context_prompt (form field) and multiple files with name "files".
    Returns JSON: { "captions": ["caption1", "caption2", ...] } in same order as files.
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
    return {"captions": list(captions)}


@router.delete("/{concept_id}")
async def delete_concept_images(
    concept_id: int,
    session: Session = Depends(get_session)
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
    # Verify concept exists
    concept = get_concept_by_id(session, concept_id)
    if not concept:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail=f"Concept with ID {concept_id} not found"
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
