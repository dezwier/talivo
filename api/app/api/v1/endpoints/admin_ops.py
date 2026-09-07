"""Admin ops snapshot (queues, pool, indexes) and cron history."""
from fastapi import APIRouter, Depends, Query, Request

from app.core.security import get_current_admin_user
from app.models.models import User
from app.schemas.admin import AdminOpsCronHistoryResponse, AdminOpsResponse
from app.services.ops_status_service import build_ops_snapshot
from app.services.admin_cron_run_service.scheduled import build_cron_history_snapshot

router = APIRouter(prefix="/admin", tags=["admin"])


@router.get("/ops", response_model=AdminOpsResponse)
async def admin_ops(
    request: Request,
    _current_user: User = Depends(get_current_admin_user),
):
    """Cheap live snapshot: queues, pool, hot-path latency, scale hints."""
    payload = await build_ops_snapshot(getattr(request.app.state, "arq_redis", None))
    return AdminOpsResponse(**payload)


@router.get("/ops/cron-history", response_model=AdminOpsCronHistoryResponse)
async def admin_ops_cron_history(
    _current_user: User = Depends(get_current_admin_user),
    job_id: str | None = Query(None, description="Limit to one YAML job id"),
):
    """Last 7 days of platform-scheduled cron runs (not Cards-tab prefills)."""
    payload = build_cron_history_snapshot(job_id=job_id)
    return AdminOpsCronHistoryResponse(**payload)
