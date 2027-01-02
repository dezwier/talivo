"""Unified daily generation quota (concepts + grammar breakdown + lemma regen)."""

from factories import make_user
from sqlmodel import Session

from app.core.database import engine
from app.services.concept_service import (
    get_daily_concept_creation_count,
    log_concept_creation_for_quota,
)
from app.services.platform_config import reset_cache_for_tests


def test_grammar_breakdown_logs_unified_concept_counter():
    reset_cache_for_tests()
    with Session(engine) as session:
        user = make_user(session, lang_learning="lt")
        assert get_daily_concept_creation_count(session, user.id) == 0
        log_concept_creation_for_quota(session, user.id)
        session.commit()
        assert get_daily_concept_creation_count(session, user.id) == 1
