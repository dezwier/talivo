"""Force update (learnfromdata shared/app_update/SPEC.md)."""
from pydantic import BaseModel, Field


class AppVersionConfigResponse(BaseModel):
    min_app_version: str = Field(
        ...,
        description="Oldest version that may run (x.y.z); older installs must update",
    )
