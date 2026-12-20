"""Variant groups: one language twice, or two variants of one language, never make a pair."""
from factories import bearer, ensure_lang, make_user
from fastapi.testclient import TestClient
from sqlmodel import Session

from app.core.database import engine
from app.services.course_service.pairs import CoursePair
from app.services.course_service.queue import catalog_pairs, course_pairs, every_pair
from app.services.language_variants import pair_allowed, variant_groups


def _languages() -> None:
    """en and us share a group (as on production); fr has none."""
    with Session(engine) as session:
        for code, name, group in (("en", "English (British)", "english"),
                                  ("us", "English (American)", "english"),
                                  ("fr", "French", None)):
            language = ensure_lang(session, code, name)
            language.variant_group = group
            session.add(language)
        session.commit()


def test_pair_allowed():
    groups = {"en": "english", "us": "english"}
    assert pair_allowed("en", "fr", groups)
    assert pair_allowed("fr", "us", groups)
    assert not pair_allowed("en", "us", groups)
    assert not pair_allowed("us", "en", groups)
    assert not pair_allowed("fr", "fr", groups)
    assert not pair_allowed(" FR", "fr", {})


def test_update_languages_refuses_a_variant_or_the_same_language(client: TestClient):
    _languages()
    user = make_user(lang_native="en", lang_learning="fr")
    headers = bearer(user)
    for body in ({"lang_learning": "us"}, {"lang_learning": "en"}, {"lang_native": "fr"}):
        response = client.patch("/api/v1/auth/update-languages", json=body, headers=headers)
        assert 400 <= response.status_code < 500, body
    with Session(engine) as session:
        saved = session.get(type(user), user.id)
        assert (saved.lang_native, saved.lang_learning) == ("en", "fr")
    ok = client.patch("/api/v1/auth/update-languages", json={"lang_native": "us"}, headers=headers)
    assert ok.status_code == 200
    assert ok.json()["user"]["lang_native"] == "us"


def test_languages_endpoint_gives_the_group(client: TestClient):
    _languages()
    data = client.get("/api/v1/languages").json()["languages"]
    groups = {lang["code"]: lang.get("variant_group") for lang in data}
    assert groups["en"] == "english" and groups["us"] == "english" and groups["fr"] is None


def test_course_jobs_skip_variant_pairs(client: TestClient):
    _languages()
    with Session(engine) as session:
        make_user(session, lang_native="en", lang_learning="us")  # set before the groups existed
        make_user(session, lang_native="en", lang_learning="fr")
        assert variant_groups(session) == {"en": "english", "us": "english"}
        stems = {p.stem for p in course_pairs(session)}
        assert "en-fr" in stems and "en-us" not in stems
        every = {p.stem for p in every_pair(session)}
        assert {"en-fr", "us-fr", "fr-en"} <= every
        assert not {"en-us", "us-en", "en-en"} & every
        among = [CoursePair("en", "us"), CoursePair("en", "fr")]
        assert [p.stem for p in catalog_pairs(session, among=among)] == ["en-fr"]

