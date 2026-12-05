"""Cron job definitions: crons.yaml, then the admin `cron_jobs` overlay (platform config).

Loading and `CRON_CONFIG_PATH` come from the shared lfd-jobs
package (learnfromdata shared/jobs/SPEC.md); this module adds Talivo's DB overlay and the
helpers the admin Config tab uses.
"""

from __future__ import annotations

import os
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from lfd_jobs import JobDef, load_jobs

CRONS_YAML = Path(__file__).resolve().parent / "crons.yaml"

CronJobDef = JobDef


@dataclass
class CronConfig:
    jobs: list[JobDef]


def _yaml_jobs() -> list[JobDef]:
    """YAML catalog plus optional CRON_CONFIG_PATH overlay. No DB."""
    env = {k: v for k, v in os.environ.items() if k == "CRON_CONFIG_PATH"}
    return load_jobs(CRONS_YAML, env=env)


def yaml_jobs_as_config_dict() -> dict[str, dict[str, Any]]:
    """Platform-config default: `{ job_id: { enabled, schedule, params } }`."""
    return {
        job.id: {"enabled": job.enabled, "schedule": job.schedule, "params": dict(job.params or {})}
        for job in _yaml_jobs()
    }


def order_cron_jobs_config(value: dict[str, Any] | None) -> dict[str, Any]:
    """Rebuild a cron_jobs map in crons.yaml order. Unknown ids stay at the end."""
    defaults = yaml_jobs_as_config_dict()
    src = value if isinstance(value, dict) else {}
    out: dict[str, Any] = {}
    for job_id, default_entry in defaults.items():
        raw = src.get(job_id, default_entry)
        out[job_id] = raw if isinstance(raw, dict) else default_entry
    for job_id, raw in src.items():
        if job_id not in out and isinstance(raw, dict):
            out[job_id] = raw
    return out


def _db_overlay() -> dict[str, Any] | None:
    from app.services.platform_config import get_raw
    from app.services.platform_config.registry import PlatformConfigKey

    overlay = get_raw(PlatformConfigKey.CRON_JOBS)
    return overlay if isinstance(overlay, dict) else None


def load_cron_config() -> CronConfig:
    """Load cron config: YAML defaults, then the admin `cron_jobs` overlay."""
    env = {k: v for k, v in os.environ.items() if k == "CRON_CONFIG_PATH"}
    return CronConfig(jobs=load_jobs(CRONS_YAML, overlay=_db_overlay, env=env))
