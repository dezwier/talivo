"""Load cron job definitions from YAML with optional DB overlay."""

from __future__ import annotations

import os
from pathlib import Path
from typing import Any

import yaml
from pydantic import BaseModel, Field

_PACKAGE_DIR = Path(__file__).resolve().parent
_DEFAULT_CONFIG_PATH = _PACKAGE_DIR / "crons.yaml"


class CronJobDef(BaseModel):
    id: str
    enabled: bool = True
    schedule: str
    params: dict[str, Any] = Field(default_factory=dict)


class CronConfig(BaseModel):
    jobs: list[CronJobDef]


def _deep_merge(base: dict[str, Any], override: dict[str, Any]) -> dict[str, Any]:
    out = dict(base)
    for k, v in override.items():
        if k in out and isinstance(out[k], dict) and isinstance(v, dict):
            out[k] = _deep_merge(out[k], v)
        else:
            out[k] = v
    return out


def _load_yaml(path: Path) -> dict[str, Any]:
    with path.open(encoding="utf-8") as f:
        data = yaml.safe_load(f)
    if data is None:
        return {}
    if not isinstance(data, dict):
        raise ValueError(f"Invalid cron config (expected mapping): {path}")
    return data


def _load_yaml_jobs() -> list[CronJobDef]:
    """YAML catalog plus optional CRON_CONFIG_PATH overlay. No DB, no env."""
    if not _DEFAULT_CONFIG_PATH.is_file():
        raise FileNotFoundError(f"Missing default cron config: {_DEFAULT_CONFIG_PATH}")

    merged = _load_yaml(_DEFAULT_CONFIG_PATH)
    extra = os.environ.get("CRON_CONFIG_PATH", "").strip()
    if extra:
        p = Path(extra)
        if not p.is_file():
            raise FileNotFoundError(f"CRON_CONFIG_PATH is not a file: {p}")
        overlay = _load_yaml(p)
        merged = _deep_merge(merged, overlay)

    raw_jobs = merged.get("jobs")
    if not isinstance(raw_jobs, list):
        raise ValueError("cron config must contain a 'jobs' list")

    jobs: list[CronJobDef] = []
    for item in raw_jobs:
        if not isinstance(item, dict):
            continue
        jobs.append(CronJobDef.model_validate(item))
    return jobs


def yaml_jobs_as_config_dict() -> dict[str, dict[str, Any]]:
    """Platform-config default: `{ job_id: { enabled, schedule, params } }`."""
    return {
        job.id: {
            "enabled": job.enabled,
            "schedule": job.schedule,
            "params": dict(job.params or {}),
        }
        for job in _load_yaml_jobs()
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


def _apply_db_overlay(jobs: list[CronJobDef]) -> list[CronJobDef]:
    try:
        from app.services.platform_config import get_raw
        from app.services.platform_config.registry import PlatformConfigKey

        overlay = get_raw(PlatformConfigKey.CRON_JOBS)
    except Exception:
        return jobs
    if not isinstance(overlay, dict):
        return jobs
    out: list[CronJobDef] = []
    for job in jobs:
        entry = overlay.get(job.id)
        if not isinstance(entry, dict):
            out.append(job)
            continue
        enabled = entry.get("enabled", job.enabled)
        schedule = entry.get("schedule", job.schedule)
        params = entry.get("params", job.params)
        out.append(
            CronJobDef(
                id=job.id,
                enabled=bool(enabled),
                schedule=str(schedule),
                params=dict(params) if isinstance(params, dict) else dict(job.params),
            )
        )
    return out


def load_cron_config() -> CronConfig:
    """Load cron config: YAML defaults, then `app_setting` cron_jobs overlay."""
    jobs = _apply_db_overlay(_load_yaml_jobs())
    return CronConfig(jobs=jobs)
