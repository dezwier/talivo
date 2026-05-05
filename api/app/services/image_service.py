"""
Image service for concept image generation and processing.
"""
import logging
import base64
import io
import requests
from pathlib import Path
from typing import Optional, Set

from fastapi import HTTPException, status
from PIL import Image as PILImage, ImageOps
from sqlmodel import Session, select
from datetime import datetime, timezone

# EXIF tag IDs for date/time
_EXIF_DATETIME_ORIGINAL = 36867
_EXIF_DATETIME = 306

from app.core.config import settings
from app.utils.assets_utils import ensure_assets_directory
from app.models.models import Concept, Topic
from app.schemas.concept import GenerateImageRequest

logger = logging.getLogger(__name__)


def crop_to_square_resize_cap(img: PILImage.Image, max_edge: int) -> PILImage.Image:
    """
    Center-crop to square, then resize so the output edge is at most max_edge.
    Never upscales: small sources stay at their native square edge (after crop).
    """
    width, height = img.size
    crop_size = min(width, height)
    left = (width - crop_size) // 2
    top = (height - crop_size) // 2
    right = left + crop_size
    bottom = top + crop_size
    img = img.crop((left, top, right, bottom))
    out_edge = min(max_edge, crop_size)
    if out_edge < crop_size:
        img = img.resize((out_edge, out_edge), PILImage.Resampling.LANCZOS)
    return img


def crop_to_square_and_resize(img: PILImage.Image, target_size: int = 300) -> PILImage.Image:
    """
    Crop image to square (center crop, equally from both sides) and resize to target size.
    
    This function:
    1. Crops the image to a square by taking the center, cropping equally from both sides
    2. Resizes the square crop to the target size
    
    Args:
        img: PIL Image to process
        target_size: Target size for the final square image (default: 300)
        
    Returns:
        Processed square image at target_size x target_size
    """
    width, height = img.size
    
    # Determine the size of the square crop (use the smaller dimension)
    crop_size = min(width, height)
    
    # Calculate crop coordinates (center crop, equally from both sides)
    left = (width - crop_size) // 2
    top = (height - crop_size) // 2
    right = left + crop_size
    bottom = top + crop_size
    
    # Crop to square
    img = img.crop((left, top, right, bottom))
    
    # Resize to target size
    img = img.resize((target_size, target_size), PILImage.Resampling.LANCZOS)
    
    return img


def build_image_prompt(term: str, description: Optional[str] = None, topic_description: Optional[str] = None) -> str:
    """
    Build the image generation prompt according to the specified format.
    
    Args:
        term: The concept term
        description: Optional concept description
        topic_description: Optional topic description
        
    Returns:
        The formatted prompt string
    """
    prompt = (
        "Create a sharp, highly detailed realistic square photograph in the context of a language learning app. "
        "Use crisp focus and clean edges; convey the meaning of this term as clearly as possible.\n\n"
    )
    prompt += f"Term or phrase: {term}\n"
    
    if description:
        prompt += f"Use this meaning: {description}\n"
    
    if topic_description:
        prompt += f"\nConsider following context when illustrating the phrase above: {topic_description}"
    
    prompt += "IMPORTANT: The image must contain NO TEXT, NO WORDS, NO LETTERS, NO WRITING, NO LABELS, and NO WRITTEN SYMBOLS of any kind. The illustration should be purely visual and convey meaning through imagery only.\n\n"
    prompt += (
        "Composition requirement: make this a full-bleed photo that reaches all four edges of the frame. "
        "Do not add any border, frame, outline, margin, matte, vignette edge, white edge, black edge, colored edge, "
        "letterboxing, or pillarboxing. The subject/background must extend to the very edge on every side.\n\n"
    )
    prompt += "Make it realistic looking.\n\n"
    return prompt


def generate_image_with_gemini(prompt: str) -> bytes:
    """
    Generate an image using Google's Gemini Imagen API.
    
    Uses the OpenAI-compatible endpoint for image generation.
    
    Args:
        prompt: The image generation prompt
        
    Returns:
        Image bytes (JPEG, square; edge capped for phone-class screens — see CONCEPT_IMAGE_MAX_EDGE)

    Raises:
        HTTPException: If image generation fails
    """
    api_key = settings.google_gemini_api_key
    if not api_key:
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Google Gemini API key not configured. Please set GOOGLE_GEMINI_API_KEY environment variable."
        )
    
    # Use Gemini's native API endpoint for image generation (OpenAI-compatible format)
    # Note: Imagen currently only available via OpenAI-compatible endpoint
    base_url = "https://generativelanguage.googleapis.com/v1beta/openai/images/generations"
    model_name = "imagen-4.0-ultra-generate-001"  # Best quality Imagen model for highest detail and precision
    
    # Use both query parameter (like other Gemini endpoints) and Authorization header (required by endpoint)
    headers = {
        "Authorization": f"Bearer {api_key}",
        "Content-Type": "application/json"
    }
    
    # 1024 = Imagen 1K square: matches CONCEPT_IMAGE_MAX_EDGE (tuned for ~3x iPhone card sizes; no wasteful 2K pipeline).
    payload = {
        "model": model_name,
        "prompt": prompt,
        "n": 1,
        "response_format": "b64_json",
        "size": "1024x1024",
    }

    try:
        logger.info(f"Generating image with Gemini Imagen model: {model_name}")
        logger.info(f"Request URL: {base_url}?key=***")
        logger.info("Request payload: %s", {**payload, "prompt": f"{prompt[:120]}..."})
        response = requests.post(
            f"{base_url}?key={api_key}",
            json=payload,
            headers=headers,
            timeout=60,
        )
        logger.info(f"Gemini API response status: {response.status_code}")
        logger.info(f"Gemini API response headers: {dict(response.headers)}")

        if not response.ok:
            try:
                error_data = response.json()
                logger.error(f"Gemini API HTTP error response: {error_data}")
                error_info = error_data.get("error", {})
                if isinstance(error_info, dict):
                    error_msg = error_info.get("message", f"HTTP {response.status_code}: {response.text[:200]}")
                else:
                    error_msg = str(error_info) if error_info else f"HTTP {response.status_code}: {response.text[:200]}"
                raise Exception(f"Gemini API error: {error_msg}")
            except ValueError:
                raise Exception(f"Gemini API HTTP error {response.status_code}: {response.text[:500]}") from None

        response.raise_for_status()
        data = response.json()
        
        # Log the full response structure for debugging
        logger.info(f"Gemini API response structure: {list(data.keys())}")
        logger.info(f"Gemini API full response: {data}")
        
        # Check for error in response first
        if "error" in data:
            error_info = data.get("error", {})
            error_msg = error_info.get("message", "Unknown error") if isinstance(error_info, dict) else str(error_info)
            logger.error(f"Gemini API returned error: {error_info}")
            raise Exception(f"Gemini API error: {error_msg}")
        
        # Check if response only contains model name (indicates an error or incomplete response)
        # This can happen if the API key doesn't have image generation access, quota exceeded, or model not available
        if len(data) == 1 and "model" in data and "data" not in data:
            error_detail = (
                f"Gemini API returned incomplete response (only model name). "
                f"Full response: {data}. "
                f"This may indicate: (1) API key doesn't have image generation access, "
                f"(2) Quota exceeded, (3) Model not available, or (4) Authentication issue. "
                f"Response status was {response.status_code}."
            )
            logger.error(error_detail)
            raise Exception(error_detail)
        
        # Log the response structure for debugging
        if "data" in data:
            logger.debug(f"Gemini API data array length: {len(data.get('data', []))}")
        else:
            logger.warning(f"Gemini API response missing 'data' field. Full response: {data}")
        
        # Extract base64 encoded image
        if "data" not in data or len(data["data"]) == 0:
            error_detail = f"No image data in response. Response keys: {list(data.keys())}. Full response: {data}"
            logger.error(error_detail)
            raise Exception(error_detail)
        
        # Check if b64_json is present
        if "b64_json" not in data["data"][0]:
            error_detail = f"Response data missing 'b64_json' field. Available keys: {list(data['data'][0].keys())}"
            logger.error(error_detail)
            raise Exception(error_detail)
        
        image_b64 = data["data"][0]["b64_json"]
        image_bytes = base64.b64decode(image_b64)

        img = PILImage.open(io.BytesIO(image_bytes))
        img = ImageOps.exif_transpose(img)
        if img.mode != "RGB":
            img = img.convert("RGB")
        img = crop_to_square_resize_cap(img, CONCEPT_IMAGE_MAX_EDGE)
        return encode_concept_jpeg(img)
        
    except requests.exceptions.RequestException as e:
        error_msg = f"Gemini API request failed: {str(e)}"
        if hasattr(e, 'response') and e.response is not None:
            try:
                error_data = e.response.json()
                error_msg += f" - Response: {error_data}"
                logger.error(f"Gemini API error response: {error_data}")
            except:
                error_msg += f" - Status: {e.response.status_code}, Body: {e.response.text[:500]}"
                logger.error(f"Gemini API error (non-JSON): Status {e.response.status_code}, Body: {e.response.text[:500]}")
        logger.error(error_msg)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to generate image with Gemini: {error_msg}"
        )
    except Exception as e:
        logger.error(f"Failed to process Gemini image response: {str(e)}")
        # Include more context in the error message
        error_detail = str(e)
        if "No image data in response" in error_detail:
            error_detail += ". The Gemini API may have returned an error or unexpected response format."
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to generate image: {error_detail}"
        )


def extract_exif_photo_date(file_content: bytes) -> Optional[datetime]:
    """
    Extract the photo taken date/time from EXIF metadata in image bytes.
    Tries DateTimeOriginal first, then DateTime. Returns timezone-aware UTC.

    Args:
        file_content: Raw image file bytes

    Returns:
        Parsed datetime in UTC, or None if no valid EXIF date found
    """
    try:
        img = PILImage.open(io.BytesIO(file_content))
        exif = img.getexif()
        if exif is None:
            return None
        # Prefer DateTimeOriginal (when photo was taken), fallback to DateTime
        date_str = exif.get(_EXIF_DATETIME_ORIGINAL) or exif.get(_EXIF_DATETIME)
        if not date_str or not isinstance(date_str, str):
            return None
        # EXIF format: "YYYY:MM:DD HH:MM:SS"
        parsed = datetime.strptime(date_str.strip(), "%Y:%m:%d %H:%M:%S")
        # EXIF typically has no timezone; treat as UTC for consistent storage
        return parsed.replace(tzinfo=timezone.utc)
    except Exception as e:
        logger.debug("Could not extract EXIF date from image: %s", e)
        return None


# Size for images sent to Gemini caption API only (in-memory, not saved)
CAPTION_IMAGE_SIZE = 200

# Max edge for stored concept images. 1024 covers ~340 logical px @ 3x (iPhone-class cards); larger uploads downscale.
CONCEPT_IMAGE_MAX_EDGE = 1024


def encode_concept_jpeg(img: PILImage.Image) -> bytes:
    """Encode as JPEG tuned for sharpness on phone screens (4:4:4 chroma, moderate file size)."""
    if img.mode != "RGB":
        img = img.convert("RGB")
    output = io.BytesIO()
    img.save(output, format="JPEG", quality=92, subsampling=0, optimize=True)
    return output.getvalue()


def resize_image_for_caption(image_bytes: bytes) -> bytes:
    """
    Resize image to CAPTION_IMAGE_SIZE x CAPTION_IMAGE_SIZE JPEG in memory only.
    Used on-the-fly for caption generation (smaller payload to Gemini). Not saved.
    """
    try:
        img = PILImage.open(io.BytesIO(image_bytes))
        img = ImageOps.exif_transpose(img)
        if img.mode != "RGB":
            img = img.convert("RGB")
        img = crop_to_square_and_resize(img, target_size=CAPTION_IMAGE_SIZE)
        output = io.BytesIO()
        img.save(output, format="JPEG", quality=80)
        return output.getvalue()
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Invalid image file: {str(e)}",
        ) from e


def process_uploaded_image(file_content: bytes) -> bytes:
    """
    Process an uploaded image file: validate, apply EXIF correction, and resize.
    Result is saved as a square JPEG with edge length at most CONCEPT_IMAGE_MAX_EDGE.

    Args:
        file_content: Raw image file bytes

    Returns:
        Processed image bytes (square JPEG)

    Raises:
        HTTPException: If image processing fails
    """
    try:
        img = PILImage.open(io.BytesIO(file_content))
        # Apply EXIF orientation correction to preserve original orientation
        img = ImageOps.exif_transpose(img)
        # Convert to RGB if necessary (handles RGBA, P, etc.)
        if img.mode != 'RGB':
            img = img.convert('RGB')
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Invalid image file: {str(e)}"
        )
    
    img = crop_to_square_resize_cap(img, CONCEPT_IMAGE_MAX_EDGE)
    return encode_concept_jpeg(img)


# Report screenshots: preserve aspect ratio (no square crop). Only downscale if a side
# exceeds this cap to bound memory and storage (LANCZOS, proportional).
MAX_REPORT_SCREENSHOT_DIM = 8192


def _resize_report_image_if_too_large(img: PILImage.Image, max_dim: int) -> PILImage.Image:
    w, h = img.size
    if max(w, h) <= max_dim:
        return img
    scale = max_dim / max(w, h)
    new_w = max(1, int(round(w * scale)))
    new_h = max(1, int(round(h * scale)))
    return img.resize((new_w, new_h), PILImage.Resampling.LANCZOS)


def process_report_screenshot_image(file_content: bytes) -> bytes:
    """
    Prepare a content-report screenshot for storage: EXIF orientation, preserve aspect
    ratio and full resolution (no square crop). Saved as PNG for lossless quality.

    Only if width or height exceeds MAX_REPORT_SCREENSHOT_DIM is the image scaled down
    proportionally (LANCZOS); otherwise dimensions are unchanged.

    Args:
        file_content: Raw image bytes (JPEG, PNG, WebP, etc. supported by Pillow)

    Returns:
        PNG image bytes

    Raises:
        HTTPException: If the file is not a valid image
    """
    try:
        img = PILImage.open(io.BytesIO(file_content))
        img = ImageOps.exif_transpose(img)
        if img.mode == "P":
            img = img.convert("RGBA")
        elif img.mode == "CMYK":
            img = img.convert("RGB")
        elif img.mode not in ("RGB", "RGBA", "LA"):
            img = img.convert("RGB")
        img = _resize_report_image_if_too_large(img, MAX_REPORT_SCREENSHOT_DIM)
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Invalid image file: {str(e)}",
        ) from e

    output = io.BytesIO()
    # Lossless PNG; compress_level 6 balances size vs. speed (still lossless).
    img.save(output, format="PNG", compress_level=6)
    return output.getvalue()


def get_concept_image_path(concept_id: int) -> Path:
    """
    Get the file path for a concept's image file.
    
    Args:
        concept_id: The concept ID
        
    Returns:
        Path to the image file
    """
    assets_dir = ensure_assets_directory()
    return assets_dir / f"{concept_id}.jpg"


def get_concept_image_url(concept_id: int) -> Optional[str]:
    """
    Get the image URL for a concept if the file exists (generated on the fly from id + extension).
    
    Args:
        concept_id: The concept ID
        
    Returns:
        URL like "/assets/{concept_id}.jpg" if file exists, else None
    """
    path = get_concept_image_path(concept_id)
    return f"/assets/{concept_id}.jpg" if path.exists() else None


def get_concept_ids_with_images() -> Set[int]:
    """
    Return set of concept IDs that have an image file on disk (for has_images filter).
    """
    assets_dir = ensure_assets_directory()
    result: Set[int] = set()
    for p in assets_dir.glob("*.jpg"):
        try:
            result.add(int(p.stem))
        except ValueError:
            continue
    return result


def get_image_path_from_url(image_url: str) -> Optional[Path]:
    """
    Get the file path from an image URL.
    
    Args:
        image_url: The image URL (e.g., "/assets/123.jpg")
        
    Returns:
        Path to the image file, or None if URL format is not supported
    """
    if not image_url or not image_url.startswith("/assets/"):
        return None
    
    image_filename = image_url.replace("/assets/", "")
    assets_dir = ensure_assets_directory()
    return assets_dir / image_filename


def save_concept_image(concept_id: int, image_bytes: bytes) -> Path:
    """
    Save image bytes to the assets directory for a concept.
    
    Args:
        concept_id: The concept ID
        image_bytes: Image bytes to save
        
    Returns:
        Path to the saved image file
    """
    image_path = get_concept_image_path(concept_id)
    
    # Explicitly remove existing file to ensure overwrite
    if image_path.exists():
        try:
            image_path.unlink()
            logger.info(f"Removed existing file {image_path} before overwriting")
        except Exception as e:
            logger.warning(f"Failed to remove existing file {image_path}: {str(e)}, will attempt to overwrite anyway")
    
    try:
        with open(image_path, "wb") as f:
            f.write(image_bytes)
        logger.info(f"Saved image to {image_path}")
    except Exception as e:
        logger.error(f"Failed to save image to {image_path}: {str(e)}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to save image: {str(e)}"
        )
    
    return image_path


def delete_concept_image_file(image_url: Optional[str]) -> bool:
    """
    Delete an image file from the assets directory if it's a local asset.
    
    Args:
        image_url: The image URL (e.g., "/assets/123.jpg")
        
    Returns:
        True if file was deleted, False otherwise
    """
    if not image_url:
        return False
    
    image_path = get_image_path_from_url(image_url)
    if not image_path:
        return False
    
    if image_path.exists():
        try:
            image_path.unlink()
            logger.info(f"Deleted image file: {image_path}")
            return True
        except Exception as e:
            logger.warning(f"Failed to delete image file {image_path}: {str(e)}")
            return False
    
    return False


def process_user_profile_image(file_content: bytes) -> bytes:
    """
    Process an uploaded user profile image file: validate, apply EXIF correction, and resize to small format.
    
    Args:
        file_content: Raw image file bytes
        
    Returns:
        Processed image bytes (150x150 JPEG)
        
    Raises:
        HTTPException: If image processing fails
    """
    try:
        img = PILImage.open(io.BytesIO(file_content))
        # Apply EXIF orientation correction to preserve original orientation
        img = ImageOps.exif_transpose(img)
        # Convert to RGB if necessary (handles RGBA, P, etc.)
        if img.mode != 'RGB':
            img = img.convert('RGB')
    except Exception as e:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Invalid image file: {str(e)}"
        )
    
    # Crop to square and resize to 150x150 (small format for profile avatars)
    img = crop_to_square_and_resize(img, target_size=150)
    
    # Convert to JPEG bytes
    output = io.BytesIO()
    img.save(output, format="JPEG", quality=95)
    return output.getvalue()


def get_user_image_path(username: str) -> Path:
    """
    Get the file path for a user's profile image file.
    
    Args:
        username: The username
        
    Returns:
        Path to the image file
    """
    assets_dir = ensure_assets_directory(subdirectories=["users"])
    return assets_dir / "users" / f"{username}.jpg"


def save_user_image(username: str, image_bytes: bytes) -> Path:
    """
    Save image bytes to the assets/users directory for a user.
    
    Args:
        username: The username
        image_bytes: Image bytes to save
        
    Returns:
        Path to the saved image file
    """
    image_path = get_user_image_path(username)
    
    # Explicitly remove existing file to ensure overwrite
    if image_path.exists():
        try:
            image_path.unlink()
            logger.info(f"Removed existing file {image_path} before overwriting")
        except Exception as e:
            logger.warning(f"Failed to remove existing file {image_path}: {str(e)}, will attempt to overwrite anyway")
    
    try:
        with open(image_path, "wb") as f:
            f.write(image_bytes)
        logger.info(f"Saved user image to {image_path}")
    except Exception as e:
        logger.error(f"Failed to save user image to {image_path}: {str(e)}")
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Failed to save image: {str(e)}"
        )
    
    return image_path


def delete_user_image_file(image_url: Optional[str]) -> bool:
    """
    Delete a user image file from the assets directory if it's a local asset.
    
    Args:
        image_url: The image URL (e.g., "/assets/users/username.jpg")
        
    Returns:
        True if file was deleted, False otherwise
    """
    if not image_url:
        return False
    
    image_path = get_image_path_from_url(image_url)
    if not image_path:
        return False
    
    if image_path.exists():
        try:
            image_path.unlink()
            logger.info(f"Deleted user image file: {image_path}")
            return True
        except Exception as e:
            logger.warning(f"Failed to delete user image file {image_path}: {str(e)}")
            return False
    
    return False


def generate_concept_image_logic(
    session: Session,
    request: GenerateImageRequest,
) -> Path:
    """
    Generate an image for a concept.
    
    This function:
    1. Validates concept exists
    2. Resolves term, description, topic_id, topic_description (with fallbacks)
    3. Builds prompt using build_image_prompt()
    4. Generates image using generate_image_with_gemini()
    5. Saves image using save_concept_image()
    6. Updates concept in database
    7. Returns image path
    
    Args:
        session: Database session
        request: GenerateImageRequest with concept_id, term, description, topic_id, topic_description
        
    Returns:
        Path to the generated image file
        
    Raises:
        ValueError: For validation errors (concept not found, term missing, etc.)
        HTTPException: For image generation failures
    """
    # Verify concept exists and get concept data
    concept = session.get(Concept, request.concept_id)
    if not concept:
        raise ValueError(f"Concept with ID {request.concept_id} not found")
    
    # Use provided term or fall back to concept.term
    term = request.term if request.term else (concept.term or "")
    if not term:
        raise ValueError("Term is required (either in request or concept)")
    
    # Use provided description or fall back to concept.description
    description = request.description if request.description else concept.description
    
    # Get topic information
    topic_description = request.topic_description
    # Get first topic_id from ConceptTopic if not provided in request
    topic_id = request.topic_id
    if not topic_id:
        from app.models.concept_topic import ConceptTopic
        concept_topic = session.exec(
            select(ConceptTopic).where(ConceptTopic.concept_id == concept.id).limit(1)
        ).first()
        if concept_topic:
            topic_id = concept_topic.topic_id
    
    if topic_id:
        topic = session.get(Topic, topic_id)
        if topic:
            # Use provided topic_description or fall back to topic.description
            if not topic_description and topic.description:
                topic_description = topic.description
    
    # Build the prompt
    prompt = build_image_prompt(
        term=term,
        description=description,
        topic_description=topic_description
    )
    
    logger.info(f"Generating image for concept {request.concept_id} with prompt: {prompt[:200]}...")
    
    # Generate the image using Gemini
    image_bytes = None
    try:
        # Try Gemini first (preferred)
        if settings.google_gemini_api_key:
            image_bytes = generate_image_with_gemini(prompt)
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
    
    # Save image to assets folder (path is concept_id.jpg; no DB URL stored)
    image_path = save_concept_image(request.concept_id, image_bytes)
    return image_path

