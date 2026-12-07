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


class PlatformConfigCronSettings:
    """The shared admin's scheduled-job settings (lfd-admin `cron_settings`), kept where Talivo
    always kept them: the platform config `cron_jobs`, one map of every job. Ops edits one job at
    a time; the map is saved whole, and dropped when it is back to crons.yaml."""

    def overlay(self) -> dict[str, Any]:
        return _db_overlay() or {}

    def put(self, job_id: str, entry: dict[str, Any]) -> None:
        current = order_cron_jobs_config(_db_overlay())
        current[job_id] = {"enabled": entry["enabled"], "schedule": entry["schedule"], "params": dict(entry.get("params") or {})}
        self._save(current)

    def delete(self, job_id: str) -> None:
        current = order_cron_jobs_config(_db_overlay())
        default = yaml_jobs_as_config_dict().get(job_id)
        if default is None:
            current.pop(job_id, None)
        else:
            current[job_id] = default
        self._save(current)

    @staticmethod
    def _save(value: dict[str, Any]) -> None:
        from sqlmodel import Session

        from app.core.database import engine
        from app.services.platform_config.service import apply_patch

        unchanged = value == yaml_jobs_as_config_dict()
        with Session(engine) as session:
            apply_patch(session, {"cron_jobs": None if unchanged else value}, admin_user_id=None)
