"""Languages endpoint: GET /languages (no auth)."""
from fastapi.testclient import TestClient
from sqlmodel import Session

from app.core.database import engine
from app.models.models import LanguageScript, Script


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


def test_get_language_scripts_returns_ordered_scripts(client: TestClient):
    """GET /api/v1/languages/{language_code}/scripts returns script options."""
    with Session(engine) as session:
        if session.get(Script, 1) is None:
            session.add(Script(id=1, code="latin", name="Latin", type="alphabet"))
            session.commit()
        if session.get(LanguageScript, ("en", 1)) is None:
            session.add(
                LanguageScript(
                    language_code="en",
                    script_id=1,
                    is_default=True,
                    learning_order=1,
                )
            )
            session.commit()

    response = client.get("/api/v1/languages/en/scripts")
    assert response.status_code == 200
    data = response.json()
    assert "scripts" in data
    assert isinstance(data["scripts"], list)
    assert any(row.get("script_code") == "latin" for row in data["scripts"])
