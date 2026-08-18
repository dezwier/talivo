"""Public app-version policy for force-update checks."""
from pydantic import BaseModel, Field


class AppVersionConfigResponse(BaseModel):
    min_app_version: str = Field(
        ...,
        description="Oldest allowed major.minor line; patch (x.y.z) is ignored",
    )
    latest_app_version: str = Field(
        ...,
        description="Current store major.minor line; patch releases are not forced",
    )
    ios_store_url: str
    android_store_url: str
