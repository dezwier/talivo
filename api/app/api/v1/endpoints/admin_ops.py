"""Admin ops snapshot (queues, pool, indexes)."""
from fastapi import APIRouter, Depends, Request

from app.core.security import get_current_admin_user
from app.models.models import User
from app.schemas.admin import AdminOpsResponse
from app.services.ops_status_service import build_ops_snapshot

router = APIRouter(prefix="/admin", tags=["admin"])


@router.get("/ops", response_model=AdminOpsResponse)
async def admin_ops(
    request: Request,
    _current_user: User = Depends(get_current_admin_user),
):
    """Cheap live snapshot: queues, pool, hot-path latency, last cron runs, scale hints."""
    payload = await build_ops_snapshot(getattr(request.app.state, "arq_redis", None))
    return AdminOpsResponse(**payload)
