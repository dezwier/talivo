"""Languages endpoint: GET /languages (no auth)."""

from factories import admin_headers, ensure_japanese_scripts, ensure_lang, ensure_script, make_user
from fastapi.testclient import TestClient
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import Language
from app.models.user import User
from app.services.platform_config import PlatformConfigKey, apply_patch, reset_cache_for_tests


def test_get_languages_returns_200_and_list(client: TestClient):
    """GET /api/v1/languages returns 200 and list of languages."""
    response = client.get("/api/v1/languages")
    assert response.status_code == 200
    data = response.json()
    assert "languages" in data
    assert isinstance(data["languages"], list)
    # Seeded in conftest
    codes = [lang["code"] for lang in data["languages"]]
    assert "en" in codes
    en = next(lang for lang in data["languages"] if lang["code"] == "en")
    assert en["has_tts"] is True
    assert "has_tts" in en
    assert en["category"] == "living"
    assert "category" in en


def test_get_languages_marks_artificial_without_tts(client: TestClient):
    """Languages without TTS mapping expose has_tts=false."""
    response = client.get("/api/v1/languages")
    assert response.status_code == 200
    by_code = {lang["code"]: lang for lang in response.json()["languages"]}
    if "eo" in by_code:
        assert by_code["eo"]["has_tts"] is False
    if "ia" in by_code:
        assert by_code["ia"]["has_tts"] is False


def test_get_languages_exposes_category_and_no_tts_for_ancient_fictional(
    client: TestClient,
):
    """New catalog fields: category, and has_tts=false for dead/fictional codes."""
    with Session(engine) as session:
        if session.get(Language, "sa") is None:
            session.add(
                Language(
                    code="sa",
                    name="Sanskrit",
                    has_gender=True,
                    category="ancient",
                )
            )
        if session.get(Language, "pi") is None:
            session.add(
                Language(
                    code="pi",
                    name="Pali",
                    has_gender=True,
                    category="ancient",
                )
            )
        if session.get(Language, "dt") is None:
            session.add(
                Language(
                    code="dt",
                    name="Dothraki",
                    category="fictional",
                )
            )
        if session.get(Language, "la") is None:
            session.add(
                Language(code="la", name="Latin", category="ancient")
            )
        session.commit()

    response = client.get("/api/v1/languages")
    assert response.status_code == 200
    by_code = {lang["code"]: lang for lang in response.json()["languages"]}
    assert by_code["sa"]["category"] == "ancient"
    assert by_code["sa"]["has_tts"] is False
    assert by_code["pi"]["category"] == "ancient"
    assert by_code["pi"]["has_tts"] is False
    assert by_code["dt"]["category"] == "fictional"
    assert by_code["dt"]["has_tts"] is False
    assert by_code["la"]["category"] == "ancient"
    assert by_code["en"]["category"] == "living"


def test_get_language_scripts_returns_ordered_scripts(client: TestClient):
    """GET /api/v1/languages/{language_code}/scripts returns script options."""
    with Session(engine) as session:
        ensure_script(session, "en", script_id=1)

    response = client.get("/api/v1/languages/en/scripts")
    assert response.status_code == 200
    data = response.json()
    assert "scripts" in data
    assert isinstance(data["scripts"], list)
    assert any(row.get("script_code") == "latin" for row in data["scripts"])


def test_get_language_scripts_excludes_hidden_scripts(client: TestClient):
    """Scripts with show_in_app=false are omitted from language script options."""
    with Session(engine) as session:
        ensure_japanese_scripts(session)

    response = client.get("/api/v1/languages/jp/scripts")
    assert response.status_code == 200
    codes = {row.get("script_code") for row in response.json()["scripts"]}
    assert "kanji" in codes
    assert "hiragana" not in codes


def test_get_languages_respects_enabled_language_override(client: TestClient):
    reset_cache_for_tests()
    with Session(engine) as session:
        ensure_lang(session, "fr", "French")
        admin = make_user(session, is_admin=True)
        apply_patch(
            session,
            {PlatformConfigKey.ENABLED_LANGUAGE_CODES.value: ["en"]},
            admin_user_id=admin.id,
        )
    reset_cache_for_tests()

    response = client.get("/api/v1/languages")
    assert response.status_code == 200
    codes = {lang["code"] for lang in response.json()["languages"]}
    assert codes == {"en"}


def test_admin_languages_catalog_lists_all_languages(client: TestClient):
    with Session(engine) as session:
        headers = admin_headers(session)
        ensure_lang(session, "fr", "French")

    reset_cache_for_tests()
    with Session(engine) as session:
        admin = session.exec(select(User).where(User.is_admin == True)).first()  # noqa: E712
        assert admin is not None
        apply_patch(
            session,
            {PlatformConfigKey.ENABLED_LANGUAGE_CODES.value: ["en"]},
            admin_user_id=admin.id,
        )
    reset_cache_for_tests()

    catalog = client.get("/api/v1/admin/languages/catalog", headers=headers)
    assert catalog.status_code == 200
    catalog_codes = {row["code"] for row in catalog.json()["languages"]}
    assert "en" in catalog_codes
    assert "fr" in catalog_codes

    public = client.get("/api/v1/languages")
    public_codes = {row["code"] for row in public.json()["languages"]}
    assert public_codes == {"en"}


def test_update_languages_rejects_disabled_code(client: TestClient, test_user):
    user, headers = test_user
    reset_cache_for_tests()
    with Session(engine) as session:
        ensure_lang(session, "fr", "French")
        admin = make_user(session, is_admin=True)
        apply_patch(
            session,
            {PlatformConfigKey.ENABLED_LANGUAGE_CODES.value: ["en"]},
            admin_user_id=admin.id,
        )
    reset_cache_for_tests()

    response = client.patch(
        "/api/v1/auth/update-languages",
        headers=headers,
        json={"lang_learning": "fr"},
    )
    assert response.status_code == 400
    assert "not enabled" in response.json()["detail"].lower()


def test_native_language_must_be_living(client: TestClient, test_user):
    """Ancient and fictional languages are for learning only."""
    _, headers = test_user
    reset_cache_for_tests()
    with Session(engine) as session:
        if session.get(Language, "la") is None:
            session.add(Language(code="la", name="Latin", category="ancient"))
            session.commit()

    response = client.patch(
        "/api/v1/auth/update-languages", headers=headers, json={"lang_native": "la"}
    )
    assert response.status_code == 400
    assert "learning language" in response.json()["detail"]

    response = client.patch(
        "/api/v1/auth/update-languages", headers=headers, json={"lang_learning": "la"}
    )
    assert response.status_code == 200
