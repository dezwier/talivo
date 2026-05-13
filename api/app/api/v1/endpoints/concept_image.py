"""
Endpoint for generating images for concepts.
"""
import asyncio
from fastapi import APIRouter, Depends, HTTPException, status, UploadFile, File, Form
from typing import List, Optional
from fastapi.responses import FileResponse
from sqlmodel import Session
import logging
from datetime import datetime, timezone

from app.core.database import get_session
from app.core.config import settings
from app.core.security import get_current_user, get_current_admin_user, get_current_user_optional
from app.models.models import User
from app.schemas.concept import GenerateImagePreviewRequest
from app.services.llm_service import call_gemini_image_caption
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
