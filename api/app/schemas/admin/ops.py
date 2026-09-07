"""Operational dashboard snapshot schemas."""

from datetime import datetime
from typing import Dict, List, Literal, Optional

from pydantic import BaseModel, Field


class AdminOpsQueueCounts(BaseModel):
    user_waiting: Optional[int] = None
    admin_cron_waiting: Optional[int] = None

class AdminOpsPoolSnapshot(BaseModel):
    size: Optional[int] = None
    checkedout: Optional[int] = None
    overflow: Optional[int] = None
    checkedin: Optional[int] = None
    process_limit: Optional[int] = None

class AdminOpsPostgresSnapshot(BaseModel):
    max_connections: Optional[int] = None
    topology_budget: int = 90
    process_limit: Optional[int] = None

class AdminOpsTraffic(BaseModel):
    json_n: int = 0
    assets_n: int = 0

class AdminOpsHotPathStats(BaseModel):
    n: int = 0
    p50_ms: Optional[int] = None
    p95_ms: Optional[int] = None
    max_ms: Optional[int] = None

class AdminOpsHint(BaseModel):
    code: str
    severity: Literal["info", "warning", "error"]
    message: str

class AdminOpsResponse(BaseModel):
    captured_at: datetime
    queue_mode: Literal["redis", "in_process"]
    queues: AdminOpsQueueCounts
    pool: AdminOpsPoolSnapshot
    postgres: AdminOpsPostgresSnapshot
    lemma_indexes: Dict[str, bool]
    traffic: AdminOpsTraffic
    hot_paths: Dict[str, AdminOpsHotPathStats]
    hints: List[AdminOpsHint]

class AdminOpsCronRun(BaseModel):
    id: str
    started_at: datetime
    finished_at: Optional[datetime] = None
    exit_code: Optional[int] = None
    duration_s: Optional[float] = None
    summary: Optional[str] = None

class AdminOpsCronHistoryJob(BaseModel):
    id: str
    enabled: bool
    schedule: str
    status: Literal["ok", "partial", "running", "failed", "never"]
    last_started_at: Optional[datetime] = None
    last_finished_at: Optional[datetime] = None
    last_exit_code: Optional[int] = None
    last_duration_s: Optional[float] = None
    ok_n: int = 0
    partial_n: int = 0
    fail_n: int = 0
    runs: List[AdminOpsCronRun] = Field(default_factory=list)

class AdminOpsCronHistoryResponse(BaseModel):
    captured_at: datetime
    since: datetime
    jobs: List[AdminOpsCronHistoryJob]
