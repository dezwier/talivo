"""Public app-version policy for force-update checks."""
from pydantic import BaseModel, Field


class AppVersionConfigResponse(BaseModel):
    min_app_version: str = Field(..., description="Clients below this version must update")
    latest_app_version: str = Field(
        ...,
        description="Live store version used as the Android/iOS-fallback required version",
    )
    ios_store_url: str
    android_store_url: str
