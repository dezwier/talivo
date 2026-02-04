"""FastAPI dependencies."""
from typing import Any, Optional

from fastapi import Request


def get_redis(request: Request) -> Optional[Any]:
    """Return ArqRedis pool if REDIS_URL is set, else None (in-process queue)."""
    return getattr(request.app.state, "arq_redis", None)
