"""Content report moderation schemas."""

from datetime import datetime
from typing import List, Optional

from pydantic import BaseModel


class ContentReportAdminItem(BaseModel):
    """One content report row for the report queue."""

    report_target_type: str = "card"
    reported_user_id: Optional[int] = None
    id: int
    concept_id: Optional[int] = None
    concept_term: str
    lemma_source_id: Optional[int] = None
    lemma_target_id: Optional[int] = None
    reason_code: str
    reason_text: Optional[str] = None
    status: str
    priority: Optional[int] = None
    created_at: datetime
    image_url: Optional[str] = None
    reported_by_user_id: int
    owned_by_user_id: int

class ContentReportListResponse(BaseModel):
    items: List[ContentReportAdminItem]
    total: int

class ContentReportDimensionsResponse(BaseModel):
    """Distinct reason codes for report filters (DB + allowed submission codes)."""

    reason_codes: List[str]
    report_target_types: List[str]

class ContentReportPatchRequest(BaseModel):
    status: Optional[str] = None
    priority: Optional[int] = None

class ContentReportPatchResponse(BaseModel):
    id: int
    status: str
    priority: Optional[int] = None
