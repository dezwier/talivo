"""Cron job definitions: crons.yaml, `CRON_CONFIG_PATH`, then the admin's settings from its Ops
page (`lfd_cron_settings`), all from the shared lfd-jobs package (learnfromdata shared/jobs/SPEC.md).
"""

from __future__ import annotations

import os
from dataclasses import dataclass, replace
from pathlib import Path

from lfd_jobs import JobDef, load_jobs
from lfd_jobs.settings import SqlCronSettings

from app.core.database import engine

CRONS_YAML = Path(__file__).resolve().parent / "crons.yaml"

cron_settings = SqlCronSettings(engine)


@dataclass
class CronConfig:
    jobs: list[JobDef]


def _env() -> dict[str, str]:
    return {k: v for k, v in os.environ.items() if k == "CRON_CONFIG_PATH"}


def yaml_jobs() -> list[JobDef]:
    """crons.yaml (and CRON_CONFIG_PATH), without the admin's settings."""
    return load_jobs(CRONS_YAML, env=_env())


def load_cron_config() -> CronConfig:
    """crons.yaml, then the admin's settings."""
    jobs = load_jobs(CRONS_YAML, overlay=cron_settings.overlay, env=_env())
    # Staging receives production settings during a refresh. Disable even new
    # jobs and YAML defaults regardless of the state of the copied database.
    if os.getenv("RAILWAY_ENVIRONMENT_NAME") == "staging":
        jobs = [replace(job, enabled=False) for job in jobs]
    return CronConfig(jobs=jobs)
