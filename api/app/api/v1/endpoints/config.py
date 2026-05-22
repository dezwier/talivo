"""Public configuration endpoints (non-secret product limits)."""
from fastapi import APIRouter

from app.schemas.public_limits import PublicLimitsResponse, TierLimits
from app.services.platform_config import PlatformConfigKey, get_int

router = APIRouter(prefix="/config", tags=["config"])


@router.get("/limits", response_model=PublicLimitsResponse)
async def get_public_limits() -> PublicLimitsResponse:
    """Return free and subscriber tier limits for in-app display."""
    return PublicLimitsResponse(
        free=TierLimits(
            daily_limit_concepts=get_int(PlatformConfigKey.DAILY_LIMIT_FREE),
            weekly_export_limit=get_int(PlatformConfigKey.WEEKLY_EXPORT_LIMIT_FREE),
            topic_islands_limit=get_int(PlatformConfigKey.TOPIC_ISLANDS_LIMIT_FREE),
            grammar_breakdown_limit=get_int(PlatformConfigKey.GRAMMAR_BREAKDOWN_LIMIT_FREE),
            ai_image_caption_limit=get_int(PlatformConfigKey.AI_IMAGE_CAPTION_LIMIT_FREE),
        ),
        subscriber=TierLimits(
            daily_limit_concepts=get_int(PlatformConfigKey.DAILY_LIMIT_SUBSCRIBER),
            weekly_export_limit=None,
            topic_islands_limit=None,
            grammar_breakdown_limit=get_int(PlatformConfigKey.GRAMMAR_BREAKDOWN_LIMIT_SUBSCRIBER),
            ai_image_caption_limit=get_int(PlatformConfigKey.AI_IMAGE_CAPTION_LIMIT_SUBSCRIBER),
        ),
    )
