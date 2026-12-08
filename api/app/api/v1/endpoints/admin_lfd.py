"""The shared admin pages, Users, Ops, Config and Analytics (learnfromdata shared/admin/SPEC.md), for Talivo.

Mounted at /api/v1/admin/lfd. Only the admin gateway (private.learnfromdata.ai) gets in.
"""
from typing import Any

from lfd_admin import AdminApp, admin_router
from lfd_jobs.runlog import SqlRunLog
from sqlmodel import Session

from app.core.analytics import analytics
from app.core.config import settings
from app.core.database import engine, get_session
from app.core.jobs import jobs
from app.crons.config import cron_settings, load_cron_config, yaml_jobs
from app.models.models import User
from app.services.ops_status_service import ops_figures
from app.services.platform_config import get_config
from app.services.subscription_service import get_subscriber_user_ids
from app.services.user_service.destructive import delete_user_account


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
        cron_defaults=yaml_jobs,
        cron_settings=cron_settings,
        runs=SqlRunLog(engine),
        ops_figures=ops_figures,
        config=get_config(),
        analytics=analytics,
    )
)
