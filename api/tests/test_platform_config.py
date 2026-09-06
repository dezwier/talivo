"""Platform configuration service and admin API."""
import uuid
from datetime import datetime, timezone

import pytest
from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.config import settings
from app.core.database import engine
from app.core.security import create_access_token
from app.models.app_setting import AppSetting
from app.models.models import Language, User
from app.services.platform_config import (
    PlatformConfigKey,
    apply_patch,
    get_gemini_grammar_article_model,
    get_gemini_grammar_breakdown_model,
    get_gemini_grammar_tag_model,
    get_gemini_grammar_tag_temperature,
    get_gemini_image_model,
    get_gemini_model,
    get_gemini_conversation_model,
    get_gemini_conversation_stt_model,
    get_int,
    get_leitner_graduation_bin,
    get_leitner_review_bin_8_plus_hours,
    get_leitner_review_interval_hours_for_bin,
    get_leitner_review_intervals_hours,
    get_raw,
    reset_cache_for_tests,
)
from app.services.platform_config.service import _DEFAULT_GRAMMAR_ARTICLE_MODEL
from app.services.platform_config.registry import DEFAULT_GEMINI_IMAGE_MODEL, REGISTRY
from app.services.language_availability_service import get_enabled_language_codes


def _admin_headers(session: Session) -> dict:
    admin = User(
        username=f"cfg_admin_{uuid.uuid4().hex[:8]}",
        email=f"cfg_admin_{uuid.uuid4().hex[:8]}@example.com",
        password=User.hash_password("password123"),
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

    with Session(engine) as session:
        row = session.get(AppSetting, PlatformConfigKey.DAILY_LIMIT_FREE.value)
        assert row is not None
        session.delete(row)
        session.commit()
    reset_cache_for_tests()
    assert get_int(PlatformConfigKey.DAILY_LIMIT_FREE) == settings.daily_limit_free


def test_validate_rejects_invalid_int():
    reset_cache_for_tests()
    with Session(engine) as session:
        _, admin_id = _admin_headers(session)
        with pytest.raises(ValueError, match="daily_limit_free"):
            apply_patch(
                session,
                {PlatformConfigKey.DAILY_LIMIT_FREE.value: -1},
                admin_user_id=admin_id,
            )


def test_validate_rejects_invalid_gemini_model():
    reset_cache_for_tests()
    with Session(engine) as session:
        _, admin_id = _admin_headers(session)
        with pytest.raises(ValueError):
            apply_patch(
                session,
                {PlatformConfigKey.GEMINI_MODEL.value: "gpt-4"},
                admin_user_id=admin_id,
            )


def test_get_gemini_model_falls_back_when_env_value_is_invalid(monkeypatch):
    reset_cache_for_tests()
    with Session(engine) as session:
        row = session.get(AppSetting, PlatformConfigKey.GEMINI_MODEL.value)
        if row is not None:
            session.delete(row)
            session.commit()
    reset_cache_for_tests()
    monkeypatch.setattr(settings, "gemini_model", "HHZEmF6wRSbiYf9d0+qcqO")
    assert get_gemini_model() == "gemini-3-flash-preview"


def test_conversation_models_default_to_flash_lite():
    reset_cache_for_tests()
    assert get_gemini_conversation_model() == "gemini-3.1-flash-lite"
    assert get_gemini_conversation_stt_model() == "gemini-3.1-flash-lite"
    assert get_gemini_model() == "gemini-3-flash-preview"


def test_unavailable_flash_lite_override_resolves_to_current_lite():
    reset_cache_for_tests()
    with Session(engine) as session:
        _, admin_id = _admin_headers(session)
        apply_patch(
            session,
            {
                PlatformConfigKey.GEMINI_CONVERSATION_MODEL.value: "gemini-2.5-flash-lite",
                PlatformConfigKey.GEMINI_CONVERSATION_STT_MODEL.value: "gemini-2.5-flash-lite",
            },
            admin_user_id=admin_id,
        )
    reset_cache_for_tests()
    assert get_gemini_conversation_model() == "gemini-3.1-flash-lite"
    assert get_gemini_conversation_stt_model() == "gemini-3.1-flash-lite"


def test_get_gemini_model_falls_back_when_db_override_is_invalid():
    reset_cache_for_tests()
    with Session(engine) as session:
        session.add(
            AppSetting(
                key=PlatformConfigKey.GEMINI_MODEL.value,
                value_json='"not-a-gemini-model"',
                updated_at=datetime.now(timezone.utc).replace(tzinfo=None),
            )
        )
        session.commit()
    try:
        reset_cache_for_tests()
        assert get_gemini_model() == "gemini-3-flash-preview"
    finally:
        with Session(engine) as session:
            row = session.get(AppSetting, PlatformConfigKey.GEMINI_MODEL.value)
            if row is not None:
                session.delete(row)
                session.commit()
        reset_cache_for_tests()


def test_exercise_flows_round_trip():
    reset_cache_for_tests()
    flows = get_raw(PlatformConfigKey.EXERCISE_FLOWS)
    assert "new" in flows
    assert len(flows["new"]) >= 1
    assert "types" in flows["new"][0]


def test_admin_platform_config_requires_admin(client: TestClient, auth_headers: dict):
    response = client.get("/api/v1/admin/platform-config", headers=auth_headers)
    assert response.status_code == 403


def test_admin_get_and_patch_platform_config(client: TestClient):
    reset_cache_for_tests()
    with Session(engine) as session:
        headers, _ = _admin_headers(session)

    get_resp = client.get("/api/v1/admin/platform-config", headers=headers)
    assert get_resp.status_code == 200
    items = get_resp.json()["items"]
    assert len(items) == len(REGISTRY)
    keys = {i["key"] for i in items}
    assert PlatformConfigKey.DAILY_LIMIT_FREE.value in keys

    patch_resp = client.patch(
        "/api/v1/admin/platform-config",
        headers=headers,
        json={"updates": {PlatformConfigKey.DAILY_LIMIT_FREE.value: 9}},
    )
    assert patch_resp.status_code == 200
    patched = {
        i["key"]: i for i in patch_resp.json()["items"]
    }
    assert patched[PlatformConfigKey.DAILY_LIMIT_FREE.value]["effective"] == 9
    assert patched[PlatformConfigKey.DAILY_LIMIT_FREE.value]["source"] == "override"

    reset_cache_for_tests()
    assert get_int(PlatformConfigKey.DAILY_LIMIT_FREE) == 9

    revert = client.patch(
        "/api/v1/admin/platform-config",
        headers=headers,
        json={"updates": {PlatformConfigKey.DAILY_LIMIT_FREE.value: None}},
    )
    assert revert.status_code == 200
    reset_cache_for_tests()
    assert get_int(PlatformConfigKey.DAILY_LIMIT_FREE) == settings.daily_limit_free


def test_grammar_tag_model_inherits_default_gemini_model():
    reset_cache_for_tests()
    assert get_gemini_grammar_tag_model() == get_gemini_model()


def test_grammar_tag_temperature_default():
    reset_cache_for_tests()
    assert get_gemini_grammar_tag_temperature() == 0.0


def test_admin_grammar_tag_model_shows_resolved_effective(client: TestClient):
    reset_cache_for_tests()
    with Session(engine) as session:
        headers, _ = _admin_headers(session)

    get_resp = client.get("/api/v1/admin/platform-config", headers=headers)
    assert get_resp.status_code == 200
    by_key = {i["key"]: i for i in get_resp.json()["items"]}
    tag_model = by_key[PlatformConfigKey.GEMINI_GRAMMAR_TAG_MODEL.value]
    assert tag_model["effective"] == ""
    assert tag_model["resolved_effective"] == get_gemini_model()
    tag_temp = by_key[PlatformConfigKey.GEMINI_GRAMMAR_TAG_TEMPERATURE.value]
    assert tag_temp["effective"] == 0.0
    assert tag_temp["default"] == 0.0


def test_grammar_article_model_defaults_to_pro():
    reset_cache_for_tests()
    assert get_gemini_grammar_article_model() == _DEFAULT_GRAMMAR_ARTICLE_MODEL


def test_grammar_breakdown_model_inherits_default_gemini_model():
    reset_cache_for_tests()
    assert get_gemini_grammar_breakdown_model() == get_gemini_model()


def test_gemini_image_model_default():
    reset_cache_for_tests()
    assert get_gemini_image_model() == DEFAULT_GEMINI_IMAGE_MODEL


def test_retired_imagen_override_resolves_to_gemini_image_model():
    reset_cache_for_tests()
    with Session(engine) as session:
        _, admin_id = _admin_headers(session)
        apply_patch(
            session,
            {PlatformConfigKey.GEMINI_IMAGE_MODEL.value: "imagen-4.0-ultra-generate-001"},
            admin_user_id=admin_id,
        )
    reset_cache_for_tests()
    assert get_gemini_image_model() == DEFAULT_GEMINI_IMAGE_MODEL


def test_validate_accepts_gemini_flash_image_model():
    reset_cache_for_tests()
    with Session(engine) as session:
        _, admin_id = _admin_headers(session)
        apply_patch(
            session,
            {PlatformConfigKey.GEMINI_IMAGE_MODEL.value: "gemini-3.1-flash-image"},
            admin_user_id=admin_id,
        )
    reset_cache_for_tests()
    assert get_gemini_image_model() == "gemini-3.1-flash-image"


def test_admin_grammar_article_model_shows_resolved_effective(client: TestClient):
    reset_cache_for_tests()
    with Session(engine) as session:
        headers, _ = _admin_headers(session)

    get_resp = client.get("/api/v1/admin/platform-config", headers=headers)
    assert get_resp.status_code == 200
    by_key = {i["key"]: i for i in get_resp.json()["items"]}
    article_model = by_key[PlatformConfigKey.GEMINI_GRAMMAR_ARTICLE_MODEL.value]
    assert article_model["effective"] == ""
    assert article_model["resolved_effective"] == _DEFAULT_GRAMMAR_ARTICLE_MODEL
    breakdown_model = by_key[PlatformConfigKey.GEMINI_GRAMMAR_BREAKDOWN_MODEL.value]
    assert breakdown_model["effective"] == ""
    assert breakdown_model["resolved_effective"] == get_gemini_model()


def test_validate_rejects_non_image_gemini_model():
    reset_cache_for_tests()
    with Session(engine) as session:
        _, admin_id = _admin_headers(session)
        with pytest.raises(ValueError):
            apply_patch(
                session,
                {PlatformConfigKey.GEMINI_IMAGE_MODEL.value: "gemini-3-flash-preview"},
                admin_user_id=admin_id,
            )


def test_admin_patch_unknown_key_400(client: TestClient):
    with Session(engine) as session:
        headers, _ = _admin_headers(session)
    resp = client.patch(
        "/api/v1/admin/platform-config",
        headers=headers,
        json={"updates": {"not_a_real_key": 1}},
    )
    assert resp.status_code == 400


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


def test_enabled_language_codes_patch_and_reset(client: TestClient):
    reset_cache_for_tests()
    with Session(engine) as session:
        headers, admin_id = _admin_headers(session)
        if session.exec(select(Language).where(Language.code == "en")).first() is None:
            session.add(Language(code="en", name="English (British)"))
        if session.exec(select(Language).where(Language.code == "fr")).first() is None:
            session.add(Language(code="fr", name="French"))
        session.commit()

    patch_resp = client.patch(
        "/api/v1/admin/platform-config",
        headers=headers,
        json={"updates": {PlatformConfigKey.ENABLED_LANGUAGE_CODES.value: ["en"]}},
    )
    assert patch_resp.status_code == 200
    reset_cache_for_tests()
    with Session(engine) as session:
        assert get_enabled_language_codes(session) == frozenset({"en"})

    revert = client.patch(
        "/api/v1/admin/platform-config",
        headers=headers,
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


def test_admin_list_shows_all_codes_as_effective_when_default(client: TestClient):
    reset_cache_for_tests()
    with Session(engine) as session:
        headers, _ = _admin_headers(session)
        if session.exec(select(Language).where(Language.code == "en")).first() is None:
            session.add(Language(code="en", name="English (British)"))
        if session.exec(select(Language).where(Language.code == "fr")).first() is None:
            session.add(Language(code="fr", name="French"))
        session.commit()

    get_resp = client.get("/api/v1/admin/platform-config", headers=headers)
    assert get_resp.status_code == 200
    by_key = {i["key"]: i for i in get_resp.json()["items"]}
    item = by_key[PlatformConfigKey.ENABLED_LANGUAGE_CODES.value]
    assert item["source"] == "default"
    assert "en" in item["effective"]
    assert "fr" in item["effective"]


def test_cron_jobs_default_matches_yaml():
    reset_cache_for_tests()
    jobs = get_raw(PlatformConfigKey.CRON_JOBS)
    assert list(jobs) == [
        "notifications",
        "trophies",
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


def test_cron_jobs_patch_overlay_and_reset(client: TestClient):
    reset_cache_for_tests()
    from app.crons.config import load_cron_config

    with Session(engine) as session:
        headers, _ = _admin_headers(session)

    jobs = get_raw(PlatformConfigKey.CRON_JOBS)
    jobs["notifications"]["enabled"] = False
    jobs["lemma_prefill"]["schedule"] = "30 1 * * *"
    patch_resp = client.patch(
        "/api/v1/admin/platform-config",
        headers=headers,
        json={"updates": {PlatformConfigKey.CRON_JOBS.value: jobs}},
    )
    assert patch_resp.status_code == 200
    reset_cache_for_tests()
    cfg = load_cron_config()
    by_id = {j.id: j for j in cfg.jobs}
    assert by_id["notifications"].enabled is False
    assert by_id["lemma_prefill"].schedule == "30 1 * * *"

    reset_resp = client.patch(
        "/api/v1/admin/platform-config",
        headers=headers,
        json={"updates": {PlatformConfigKey.CRON_JOBS.value: None}},
    )
    assert reset_resp.status_code == 200
    reset_cache_for_tests()
    restored = {j.id: j for j in load_cron_config().jobs}
    assert restored["notifications"].enabled is True
    assert restored["lemma_prefill"].schedule == "0 1 * * *"


def test_admin_cron_jobs_list_uses_yaml_order_even_if_overlay_is_scrambled(
    client: TestClient,
):
    reset_cache_for_tests()
    from app.crons.config import yaml_jobs_as_config_dict

    with Session(engine) as session:
        headers, _ = _admin_headers(session)

    expected = list(yaml_jobs_as_config_dict())
    jobs = get_raw(PlatformConfigKey.CRON_JOBS)
    scrambled = {key: jobs[key] for key in reversed(list(jobs))}
    patch_resp = client.patch(
        "/api/v1/admin/platform-config",
        headers=headers,
        json={"updates": {PlatformConfigKey.CRON_JOBS.value: scrambled}},
    )
    assert patch_resp.status_code == 200
    reset_cache_for_tests()
    get_resp = client.get("/api/v1/admin/platform-config", headers=headers)
    assert get_resp.status_code == 200
    item = next(i for i in get_resp.json()["items"] if i["key"] == "cron_jobs")
    assert list(item["default"]) == expected
    assert list(item["effective"]) == expected


def test_cron_jobs_patch_rejects_unknown_id(client: TestClient):
    reset_cache_for_tests()
    with Session(engine) as session:
        headers, _ = _admin_headers(session)
    jobs = get_raw(PlatformConfigKey.CRON_JOBS)
    jobs["not_a_job"] = {"enabled": True, "schedule": "*/15 * * * *", "params": {}}
    resp = client.patch(
        "/api/v1/admin/platform-config",
        headers=headers,
        json={"updates": {PlatformConfigKey.CRON_JOBS.value: jobs}},
    )
    assert resp.status_code == 400
    assert "Unknown cron job" in resp.json()["detail"]


def test_get_redis_version_warns_once_then_stays_disabled(monkeypatch, caplog):
    import redis as redis_mod

    from app.services.platform_config import cache as config_cache

    reset_cache_for_tests()
    monkeypatch.setattr(settings, "redis_url", "redis://redis.railway.internal:6379/0")

    class _Boom:
        def get(self, _key):
            raise ConnectionError("nodename nor servname provided")

    monkeypatch.setattr(redis_mod, "from_url", lambda *_a, **_k: _Boom())
    caplog.set_level("WARNING", logger="app.services.platform_config.cache")
    assert config_cache.get_redis_version() is None
    assert config_cache.get_redis_version() is None
    warnings = [
        r.getMessage()
        for r in caplog.records
        if "Failed to read platform_config version from Redis" in r.getMessage()
    ]
    assert len(warnings) == 1
    reset_cache_for_tests()


def test_admin_patch_xp_rewards_and_cefr_milestones(client: TestClient):
    reset_cache_for_tests()
    with Session(engine) as session:
        headers, _admin = _admin_headers(session)

    from app.services.platform_config.progress_defaults import default_xp_rewards

    rewards = default_xp_rewards()
    rewards["talks"]["word_sent"] = 15
    patch_resp = client.patch(
        "/api/v1/admin/platform-config",
        headers=headers,
        json={"updates": {PlatformConfigKey.XP_REWARDS.value: rewards}},
    )
    assert patch_resp.status_code == 200
    patched = {i["key"]: i for i in patch_resp.json()["items"]}
    assert patched["xp_rewards"]["effective"]["talks"]["word_sent"] == 15
    assert patched["xp_rewards"]["group"] == "progress"

    bad = client.patch(
        "/api/v1/admin/platform-config",
        headers=headers,
        json={
            "updates": {
                PlatformConfigKey.CEFR_MILESTONES.value: {
                    "A1": {"complete_all_words": True}
                }
            }
        },
    )
    assert bad.status_code == 400

    client.patch(
        "/api/v1/admin/platform-config",
        headers=headers,
        json={"updates": {PlatformConfigKey.XP_REWARDS.value: None}},
    )
    reset_cache_for_tests()
