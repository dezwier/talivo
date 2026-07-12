"""Platform configuration service and admin API."""
from datetime import datetime
import uuid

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
    get_int,
    get_leitner_graduation_bin,
    get_leitner_review_bin_8_plus_hours,
    get_leitner_review_interval_hours_for_bin,
    get_leitner_review_intervals_hours,
    get_raw,
    reset_cache_for_tests,
)
from app.services.platform_config.service import _DEFAULT_GRAMMAR_ARTICLE_MODEL
from app.services.platform_config.registry import REGISTRY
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


def test_validate_rejects_decreasing_leitner_review_intervals():
    reset_cache_for_tests()
    with Session(engine) as session:
        _, admin_id = _admin_headers(session)
        with pytest.raises(
            ValueError,
            match="leitner_review_bin_8_plus_hours must be >= leitner_review_bin_7_hours",
        ):
            apply_patch(
                session,
                {
                    PlatformConfigKey.LEITNER_REVIEW_BIN_7_HOURS.value: 336,
                    PlatformConfigKey.LEITNER_REVIEW_BIN_8_PLUS_HOURS.value: 100,
                },
                admin_user_id=admin_id,
            )


def test_legacy_decreasing_leitner_review_intervals_do_not_go_negative():
    reset_cache_for_tests()
    key = PlatformConfigKey.LEITNER_REVIEW_BIN_8_PLUS_HOURS.value
    with Session(engine) as session:
        original = session.get(AppSetting, key)
        original_payload = original.value_json if original is not None else None
        original_updated_at = original.updated_at if original is not None else None
        original_updated_by = (
            original.updated_by_user_id if original is not None else None
        )

        try:
            if original is None:
                session.add(
                    AppSetting(
                        key=key,
                        value_json="100",
                        updated_at=datetime.utcnow(),
                    )
                )
            else:
                original.value_json = "100"
                session.add(original)
            session.commit()
            reset_cache_for_tests()

            assert get_leitner_review_interval_hours_for_bin(8) == 100
            assert get_leitner_review_interval_hours_for_bin(9) == 100
            assert get_leitner_review_interval_hours_for_bin(10) == 100
        finally:
            row = session.get(AppSetting, key)
            if original_payload is None:
                if row is not None:
                    session.delete(row)
            elif row is not None:
                row.value_json = original_payload
                row.updated_at = original_updated_at  # type: ignore[assignment]
                row.updated_by_user_id = original_updated_by
                session.add(row)
            session.commit()
            reset_cache_for_tests()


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
    assert get_gemini_image_model() == "imagen-4.0-ultra-generate-001"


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


def test_validate_rejects_invalid_imagen_model():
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
