"""The shared admin pages, Users, Ops, Config and Analytics (learnfromdata shared/admin/SPEC.md), for Talivo.

Mounted at /api/v1/admin/lfd. Only the admin gateway (private.learnfromdata.ai) gets in.
"""
from typing import Any

from lfd_admin import AdminApp, admin_router
from sqlmodel import Session, select

from app.core.analytics import analytics
from app.core.config import settings
from app.core.database import get_session
from app.core.jobs import jobs
from app.crons.config import PlatformConfigCronSettings, _yaml_jobs, load_cron_config
from app.models.models import User
from app.models.scheduled_cron_run import ScheduledCronRun
from app.services.ops_status_service import ops_figures
from app.services.platform_config import get_config
from app.services.subscription_service import get_subscriber_user_ids
from app.services.user_service.destructive import delete_user_account


class ScheduledRuns:
    """Talivo's scheduled job history (scheduled_cron_run), as lfd-admin reads a run log."""

    def recent(self, job_id: str | None = None, limit: int = 50) -> list[dict[str, Any]]:
        from app.core.database import engine

        query = select(ScheduledCronRun).order_by(ScheduledCronRun.started_at.desc()).limit(limit)
        if job_id:
            query = query.where(ScheduledCronRun.job_id == job_id)
        with Session(engine) as session:
            return [run.model_dump() for run in session.exec(query).all()]


def _columns(session: Session, users: list[User]) -> dict[int, dict[str, Any]]:
    return {
        u.id: {
            "Native": u.lang_native or None,
            "Learning": u.lang_learning or None,
            "Daily goal": u.daily_goal,
            "Trophies (write / learn / graduate)": f"{u.trophy_write_count} / {u.trophy_learn_count} / {u.trophy_graduate_count}",
            "Time zone": u.timezone,
        }
        for u in users
    }


router = admin_router(
    AdminApp(
        session=get_session,
        user_model=User,
        name_fields=("full_name", "username"),
        delete_user=delete_user_account,
        gateway_key=lambda: settings.admin_gateway_key,
        gateway_user_email=lambda: settings.admin_gateway_user_email,
        premium_ids=get_subscriber_user_ids,
        user_columns=_columns,
        jobs=jobs,
        scheduled=lambda: load_cron_config().jobs,
        # Editable in Ops; kept in the platform config `cron_jobs`, as before.
        cron_defaults=_yaml_jobs,
        cron_settings=PlatformConfigCronSettings(),
        runs=ScheduledRuns(),
        ops_figures=ops_figures,
        config=get_config(),
        analytics=analytics,
    )
)
