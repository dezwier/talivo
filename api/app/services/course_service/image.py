"""A theory card's image: a photo made from the card's ``visual``, stored like a word card's."""
from __future__ import annotations

import time
from typing import Any, Optional

from sqlmodel import Session

from app.core.exceptions import InfrastructureError
from app.core.llm import get_llm
from app.models.theory_card import TheoryCard
from app.schemas.course import TheoryCardContent
from app.services.ai_model_service import current_model
from app.services.course_service.content import stored_content
from app.services.image_service.prompting import _IMAGE_SOURCE_DELIM, build_image_static_user_prefix
from app.services.image_service.service import concept_image_webp
from app.services.image_service.versions import local_asset_file, model_path_segment
from app.services.llm_service import usage_dict
from app.services.object_storage import object_storage_enabled, public_asset_url, put_public_bytes

IMAGE_CONTENT_TYPE = "image/webp"

_SCENE = """Scene to show:

{visual}

The photo is printed small, about 4 cm wide: one clear subject, a simple background, nothing small
that matters."""


def theory_image_prompt(content: TheoryCardContent) -> str:
    """The word cards' static image prompt, then the scene of the card's visual."""
    return build_image_static_user_prefix() + _IMAGE_SOURCE_DELIM + _SCENE.replace("{visual}", content.visual)


def theory_image_path(card_id: int, model: str) -> str:
    return f"/assets/theory/{card_id}/{model_path_segment(model)}.webp"


def generate_card_image(session: Session, card: TheoryCard) -> dict[str, Any]:
    """Make, store and record the card's image (the caller commits); returns the usage."""
    content = stored_content(card.id, card.content)
    if content is None:
        raise ValueError(f"Theory card {card.id} has no content to make an image from")
    prompt = theory_image_prompt(content)
    result = get_llm().image(prompt, feature="theory_image", size="1024x1024")
    data = concept_image_webp(result.value)
    usage = usage_dict(result.usage)
    usage["images_generated"] = 1
    model = str(usage.get("model_name") or current_model("image"))
    path = theory_image_path(card.id, model)
    if object_storage_enabled():
        put_public_bytes(path, data, IMAGE_CONTENT_TYPE)
    else:
        try:
            file = local_asset_file(path)
            file.parent.mkdir(parents=True, exist_ok=True)
            file.write_bytes(data)
        except OSError as exc:
            raise InfrastructureError(f"Failed to save image: {exc}") from exc
    now = int(time.time())
    card.image_path = path
    card.image_mtime = max(now, (card.image_mtime or 0) + 1)  # a new ?v= even within the same second
    card.image_model = model[:64]
    session.add(card)
    return usage


def image_url(card: TheoryCard) -> Optional[str]:
    return public_asset_url(card.image_path, version=card.image_mtime) if card.image_path else None
