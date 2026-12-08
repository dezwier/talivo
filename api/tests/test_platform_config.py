"""Talivo's admin settings (lfd-config) and their Config page in the shared admin (lfd-admin)."""
import uuid

import pytest
from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.config import settings
from app.core.database import engine
from app.core.security import create_access_token
from app.models.models import Language, User
from app.services.language_availability_service import get_enabled_language_codes
from app.services.platform_config import (
    PlatformConfigKey,
    apply_patch,
    get_int,
    get_leitner_graduation_bin,
    get_leitner_review_bin_8_plus_hours,
    get_leitner_review_interval_hours_for_bin,
    get_leitner_review_intervals_hours,
    get_raw,
    reset_cache_for_tests,
)
from app.services.platform_config.registry import REGISTRY

CONFIG = "/api/v1/admin/lfd/config"


def _admin_headers(session: Session) -> dict:
    admin = User(
        username=f"cfg_admin_{uuid.uuid4().hex[:8]}",
        email=f"cfg_admin_{uuid.uuid4().hex[:8]}@example.com",
        lang_native="en",
        lang_learning="",
        is_admin=True,
    )
    session.add(admin)
    session.commit()
    session.refresh(admin)
    token = create_access_token(data={"sub": str(admin.id)})
    return {"Authorization": f"Bearer {token}"}, admin.id


def test_get_int_uses_settings_default_when_no_db_row():
    reset_cache_for_tests()
    assert get_int(PlatformConfigKey.DAILY_LIMIT_FREE) == settings.daily_limit_free


def test_leitner_defaults_and_interval_lookup():
    reset_cache_for_tests()
    assert get_leitner_review_intervals_hours() == [3, 12, 24, 48, 96, 168, 336]
    assert get_leitner_review_bin_8_plus_hours() == 672
    assert get_leitner_graduation_bin() == 8
    assert get_leitner_review_interval_hours_for_bin(1) == 3
    assert get_leitner_review_interval_hours_for_bin(7) == 336
    assert get_leitner_review_interval_hours_for_bin(8) == 672
    assert get_leitner_review_interval_hours_for_bin(9) == 672 + 336
    assert get_leitner_review_interval_hours_for_bin(10) == 672 + 2 * 336


def test_db_override_wins_and_delete_restores_default():
    reset_cache_for_tests()
    with Session(engine) as session:
        _, admin_id = _admin_headers(session)
        apply_patch(
            session,
            {PlatformConfigKey.DAILY_LIMIT_FREE.value: 7},
            admin_user_id=admin_id,
        )
    reset_cache_for_tests()
    assert get_int(PlatformConfigKey.DAILY_LIMIT_FREE) == 7

    apply_patch(None, {PlatformConfigKey.DAILY_LIMIT_FREE.value: None})
    reset_cache_for_tests()
    assert get_int(PlatformConfigKey.DAILY_LIMIT_FREE) == settings.daily_limit_free


def test_validate_rejects_invalid_int():
    reset_cache_for_tests()
    with Session(engine) as session:
        _, admin_id = _admin_headers(session)
        with pytest.raises(ValueError, match="Daily generation limit"):
            apply_patch(
                session,
                {PlatformConfigKey.DAILY_LIMIT_FREE.value: -1},
                admin_user_id=admin_id,
            )


def test_exercise_flows_round_trip():
    reset_cache_for_tests()
    flows = get_raw(PlatformConfigKey.EXERCISE_FLOWS)
    assert "new" in flows
    assert len(flows["new"]) >= 1
    assert "types" in flows["new"][0]


def test_config_page_only_for_the_gateway(client: TestClient, auth_headers: dict, monkeypatch):
    monkeypatch.setattr(settings, "admin_gateway_key", "gateway-test-key-0123456789")
    assert client.get(CONFIG, headers=auth_headers).status_code == 401


def test_config_page_lists_and_changes_settings(admin_client: TestClient):
    reset_cache_for_tests()
    items = admin_client.get(CONFIG).json()["items"]
    assert len(items) == len(REGISTRY) - 1  # cron_jobs is edited under Ops
    assert items[0]["group"] == "App"
    assert PlatformConfigKey.DAILY_LIMIT_FREE.value in {i["key"] for i in items}

    patched = admin_client.patch(CONFIG, json={"updates": {PlatformConfigKey.DAILY_LIMIT_FREE.value: 9}})
    assert patched.status_code == 200
    item = {i["key"]: i for i in patched.json()["items"]}[PlatformConfigKey.DAILY_LIMIT_FREE.value]
    assert item["value"] == 9 and item["custom"] and item["updated_by"] == admin_client.admin_email
    assert get_int(PlatformConfigKey.DAILY_LIMIT_FREE) == 9

    assert admin_client.patch(CONFIG, json={"updates": {PlatformConfigKey.DAILY_LIMIT_FREE.value: None}}).status_code == 200
    assert get_int(PlatformConfigKey.DAILY_LIMIT_FREE) == settings.daily_limit_free
    history = admin_client.get(f"{CONFIG}/history").json()["items"]
    assert [h["value"] for h in history[:2]] == [None, 9]


def test_config_page_refuses_unknown_keys(admin_client: TestClient):
    assert admin_client.patch(CONFIG, json={"updates": {"not_a_real_key": 1}}).status_code == 422


def test_enabled_language_codes_default_is_all_catalog():
    reset_cache_for_tests()
    with Session(engine) as session:
        if session.exec(select(Language).where(Language.code == "en")).first() is None:
            session.add(Language(code="en", name="English (British)"))
        if session.exec(select(Language).where(Language.code == "fr")).first() is None:
            session.add(Language(code="fr", name="French"))
        session.commit()
        enabled = get_enabled_language_codes(session)
        assert "en" in enabled
        assert "fr" in enabled


def test_enabled_language_codes_patch_and_reset(admin_client: TestClient):
    reset_cache_for_tests()
    with Session(engine) as session:
        if session.exec(select(Language).where(Language.code == "en")).first() is None:
            session.add(Language(code="en", name="English (British)"))
        if session.exec(select(Language).where(Language.code == "fr")).first() is None:
            session.add(Language(code="fr", name="French"))
        session.commit()

    patch_resp = admin_client.patch(
        CONFIG,
        json={"updates": {PlatformConfigKey.ENABLED_LANGUAGE_CODES.value: ["en"]}},
    )
    assert patch_resp.status_code == 200
    reset_cache_for_tests()
    with Session(engine) as session:
        assert get_enabled_language_codes(session) == frozenset({"en"})

    revert = admin_client.patch(
        CONFIG,
        json={"updates": {PlatformConfigKey.ENABLED_LANGUAGE_CODES.value: None}},
    )
    assert revert.status_code == 200
    reset_cache_for_tests()
    with Session(engine) as session:
        enabled = get_enabled_language_codes(session)
        assert "en" in enabled
        assert "fr" in enabled


def test_enabled_language_codes_rejects_unknown_code():
    reset_cache_for_tests()
    with Session(engine) as session:
        _, admin_id = _admin_headers(session)
        with pytest.raises(ValueError, match="Unknown language code"):
            apply_patch(
                session,
                {PlatformConfigKey.ENABLED_LANGUAGE_CODES.value: ["zz"]},
                admin_user_id=admin_id,
            )


def test_admin_list_shows_all_codes_as_effective_when_default(admin_client: TestClient):
    reset_cache_for_tests()
    with Session(engine) as session:
        if session.exec(select(Language).where(Language.code == "en")).first() is None:
            session.add(Language(code="en", name="English (British)"))
        if session.exec(select(Language).where(Language.code == "fr")).first() is None:
            session.add(Language(code="fr", name="French"))
        session.commit()

    get_resp = admin_client.get(CONFIG)
    assert get_resp.status_code == 200
    by_key = {i["key"]: i for i in get_resp.json()["items"]}
    item = by_key[PlatformConfigKey.ENABLED_LANGUAGE_CODES.value]
    assert item["custom"] is False
    assert "en" in item["value"]
    assert "fr" in item["value"]


def test_cron_jobs_default_matches_yaml():
    reset_cache_for_tests()
    jobs = get_raw(PlatformConfigKey.CRON_JOBS)
    assert list(jobs) == [
        "notifications",
        "trophies",
        "analytics_prune",
        "image_prefill",
        "lemma_prefill",
        "grammar_breakdown_prefill",
        "grammar_import",
        "grammar_catalog",
        "grammar_articles",
        "grammar_article_quiz",
        "grammar_tag_lemmas",
    ]
    assert jobs["notifications"]["enabled"] is True
    assert jobs["notifications"]["schedule"] == "*/15 * * * *"
    assert "media_mtime_backfill" not in jobs


def test_cron_jobs_patch_overlay_and_reset():
    reset_cache_for_tests()
    from app.crons.config import load_cron_config

    jobs = get_raw(PlatformConfigKey.CRON_JOBS)
    jobs["notifications"]["enabled"] = False
    jobs["lemma_prefill"]["schedule"] = "30 1 * * *"
    apply_patch(None, {PlatformConfigKey.CRON_JOBS.value: jobs})
    by_id = {j.id: j for j in load_cron_config().jobs}
    assert by_id["notifications"].enabled is False
    assert by_id["lemma_prefill"].schedule == "30 1 * * *"

    apply_patch(None, {PlatformConfigKey.CRON_JOBS.value: None})
    restored = {j.id: j for j in load_cron_config().jobs}
    assert restored["notifications"].enabled is True
    assert restored["lemma_prefill"].schedule == "0 1 * * *"


def test_cron_jobs_keep_yaml_order_even_if_overlay_is_scrambled():
    reset_cache_for_tests()
    from app.crons.config import yaml_jobs_as_config_dict
    from app.services.platform_config import get_config

    expected = list(yaml_jobs_as_config_dict())
    jobs = get_raw(PlatformConfigKey.CRON_JOBS)
    apply_patch(None, {PlatformConfigKey.CRON_JOBS.value: {key: jobs[key] for key in reversed(list(jobs))}})
    assert list(get_raw(PlatformConfigKey.CRON_JOBS)) == expected
    item = next(i for i in get_config().items(include_hidden=True) if i["key"] == "cron_jobs")
    assert list(item["default"]) == expected
    assert list(item["value"]) == expected


def test_cron_jobs_patch_rejects_unknown_id():
    reset_cache_for_tests()
    jobs = get_raw(PlatformConfigKey.CRON_JOBS)
    jobs["not_a_job"] = {"enabled": True, "schedule": "*/15 * * * *", "params": {}}
    with pytest.raises(ValueError, match="Unknown cron job"):
        apply_patch(None, {PlatformConfigKey.CRON_JOBS.value: jobs})


def test_admin_patch_xp_rewards_and_cefr_milestones(admin_client: TestClient):
    reset_cache_for_tests()
    from app.services.platform_config.progress_defaults import default_xp_rewards

    rewards = default_xp_rewards()
    rewards["talks"]["word_sent"] = 15
    patch_resp = admin_client.patch(CONFIG, json={"updates": {PlatformConfigKey.XP_REWARDS.value: rewards}})
    assert patch_resp.status_code == 200
    patched = {i["key"]: i for i in patch_resp.json()["items"]}
    assert patched["xp_rewards"]["value"]["talks"]["word_sent"] == 15
    assert patched["xp_rewards"]["group"] == "Progress"

    bad = admin_client.patch(
        CONFIG,
        json={"updates": {PlatformConfigKey.CEFR_MILESTONES.value: {"A1": {"complete_all_words": True}}}},
    )
    assert bad.status_code == 422

    admin_client.patch(CONFIG, json={"updates": {PlatformConfigKey.XP_REWARDS.value: None}})
    reset_cache_for_tests()
