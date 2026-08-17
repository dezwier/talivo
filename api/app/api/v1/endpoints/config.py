"""Public configuration endpoints (non-secret product limits)."""
from fastapi import APIRouter

from app.schemas.app_version import AppVersionConfigResponse
from app.schemas.public_limits import PublicLimitsResponse, TierLimits
from app.services.platform_config import PlatformConfigKey, get_int, get_str

router = APIRouter(prefix="/config", tags=["config"])

_IOS_STORE_URL = "https://apps.apple.com/app/id6760356077"
_ANDROID_STORE_URL = (
    "https://play.google.com/store/apps/details?id=ai.learnfromdata.talivo"
)


@router.get("/limits", response_model=PublicLimitsResponse)
def get_public_limits() -> PublicLimitsResponse:
    """Return free and subscriber tier limits for in-app display."""
    return PublicLimitsResponse(
        free=TierLimits(
            daily_limit_concepts=get_int(PlatformConfigKey.DAILY_LIMIT_FREE),
            weekly_export_limit=get_int(PlatformConfigKey.WEEKLY_EXPORT_LIMIT_FREE),
            topic_islands_limit=get_int(PlatformConfigKey.TOPIC_ISLANDS_LIMIT_FREE),
            ai_image_caption_limit=get_int(PlatformConfigKey.AI_IMAGE_CAPTION_LIMIT_FREE),
        ),
        subscriber=TierLimits(
            daily_limit_concepts=get_int(PlatformConfigKey.DAILY_LIMIT_SUBSCRIBER),
            weekly_export_limit=None,
            topic_islands_limit=None,
            ai_image_caption_limit=get_int(PlatformConfigKey.AI_IMAGE_CAPTION_LIMIT_SUBSCRIBER),
        ),
    )


@router.get("/app-version", response_model=AppVersionConfigResponse)
def get_app_version_config() -> AppVersionConfigResponse:
    """Minimum and latest app versions used to force store updates."""
    return AppVersionConfigResponse(
        min_app_version=get_str(PlatformConfigKey.MIN_APP_VERSION),
        latest_app_version=get_str(PlatformConfigKey.LATEST_APP_VERSION),
        ios_store_url=_IOS_STORE_URL,
        android_store_url=_ANDROID_STORE_URL,
    )
