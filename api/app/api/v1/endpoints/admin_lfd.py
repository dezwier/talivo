"""The shared admin pages, Users, Ops, Config and Analytics (learnfromdata shared/admin/SPEC.md), for Talivo.

Mounted at /api/v1/admin/lfd. Only the admin gateway (private.learnfromdata.ai) gets in.
"""
from datetime import datetime
from typing import Any, Callable

from lfd_admin import AdminApp, admin_router
from lfd_jobs.runlog import SqlRunLog
from sqlalchemy import func
from sqlmodel import Session, select

from app.core.analytics import analytics
from app.core.config import settings
from app.core.database import engine, get_session
from app.core.jobs import jobs
from app.crons.config import cron_settings, load_cron_config, yaml_jobs
from app.crons.topic_filter import topic_level_key
from app.models.models import (
    Exercise,
    Language,
    Lesson,
    Topic,
    User,
    UserLemmaScript,
    UserSymbolCard,
    UserTheoryCard,
)
from app.services.admin_cards.filters import language_names
from app.services.generation_models import MODEL_JOBS, choices, default_model
from app.services.language_availability_service import get_enabled_language_codes
from app.services.ops_status_service import ops_figures
from app.services.platform_config import get_config
from app.services.subscription_service import get_subscriber_user_ids
from app.services.user_service.destructive import delete_user_account


def _columns(session: Session, users: list[User]) -> dict[int, dict[str, Any]]:
    """Native and Learning by the languages' full names (the code when it has none)."""
    names = language_names(session)

    def name(code: str | None) -> str | None:
        return names.get(code) or code if code else None

    return {
        u.id: {
            "Native": name(u.lang_native),
            "Learning": name(u.lang_learning),
            "Daily goal": u.daily_goal,
            "Trophies (write / learn / graduate)": f"{u.trophy_write_count} / {u.trophy_learn_count} / {u.trophy_graduate_count}",
            "Time zone": u.timezone,
        }
        for u in users
    }


def _activity(session: Session, start: datetime, end: datetime, bucket: Callable[[Any], Any]) -> dict[str, list]:
    """Analytics > Users: what each user did per day (or hour) of the period. A card is learned
    when it enters the user's deck (a word, a rule or a symbol, at the end of its first lesson)."""

    def counted(user_id: Any, at: Any, *joins: Any) -> list:
        when = bucket(at)
        query = select(user_id, when, func.count()).where(at >= start, at < end).group_by(user_id, when)
        for join in joins:
            query = query.join(join)
        return list(session.exec(query).all())

    return {
        "Cards learned": [
            *counted(UserLemmaScript.user_id, UserLemmaScript.created_time),
            *counted(UserTheoryCard.user_id, UserTheoryCard.created_time),
            *counted(UserSymbolCard.user_id, UserSymbolCard.created_time),
        ],
        "Lessons": counted(Lesson.user_id, Lesson.end_time),
        "Exercises": counted(Lesson.user_id, Exercise.end_time, Exercise),
    }


def _param_options() -> dict[str, dict[str, list[dict[str, str]]]]:
    """Ops' choices for the prefills' params: public topics in level order (A1.1 Vocab before
    A1.2 Vocab; the jobs take their names) and the enabled languages."""
    with Session(engine) as session:
        names = session.exec(select(Topic.name).where(Topic.visibility == "public")).all()
        enabled = get_enabled_language_codes(session)
        languages = session.exec(select(Language.code, Language.name).order_by(Language.name)).all()
    topics = [{"value": n, "label": n} for n in sorted({n for n in names if n}, key=topic_level_key)]
    langs = [{"value": code, "label": f"{name} ({code})"} for code, name in languages if code in enabled]
    options = {
        "vocab_image": {"topics": topics},
        "vocab_lemma": {"topics": topics, "languages": langs},
        "vocab_breakdown": {"topics": topics, "languages": langs},
    }
    for job in MODEL_JOBS:
        options.setdefault(job, {})["generation_model"] = [
            {"value": "", "label": f"Default ({default_model(job)})"},
            *[{"value": model, "label": model} for model in choices(job)],
        ]
    return options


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
        user_filters={"Native": "lang_native", "Learning": "lang_learning"},
        user_filter_names=language_names,
        user_activity=_activity,
        jobs=jobs,
        scheduled=lambda: load_cron_config().jobs,
        cron_defaults=yaml_jobs,
        cron_settings=cron_settings,
        param_options=_param_options,
        runs=SqlRunLog(engine),
        ops_figures=ops_figures,
        config=get_config(),
        analytics=analytics,
    )
)
