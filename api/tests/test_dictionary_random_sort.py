"""Dictionary sort ``random``: one shuffle per seed, so pages neither repeat nor skip cards."""

import uuid

from factories import ensure_script, learn_in
from fastapi.testclient import TestClient
from sqlmodel import Session

from app.core.database import engine
from tests.lessons.conftest import FILTER_CONFIG
from tests.lessons.helpers import _create_concept_unit


def _pages(client: TestClient, headers: dict, user_id: int, tag: str, seed: int | None) -> list[str]:
    terms: list[str] = []
    for page in (1, 2, 3, 4):
        body = {
            "filter_config": {**FILTER_CONFIG, "user_id": user_id, "search": tag, "only_own_concepts": True},
            "page": page,
            "page_size": 5,
            "sort_by": "random",
        }
        if seed is not None:
            body["random_seed"] = seed
        response = client.post("/api/v1/dictionary", json=body, headers=headers)
        assert response.status_code == 200, response.text
        terms += [item["concept_term"] for item in response.json()["items"]]
    return terms


def test_random_pages_cover_every_card_once_and_a_new_seed_reshuffles(client: TestClient, test_user):
    user, headers = test_user
    tag = f"rnd{uuid.uuid4().hex[:6]}"
    with Session(engine) as session:
        learn_in(session, user.id)
        ensure_script(session, "en", script_id=1)
        for i in range(17):
            _create_concept_unit(session, user.id, term=f"{tag}{i:02d}", with_user_lemma_script=False, script_id=1)

    first = _pages(client, headers, user.id, tag, seed=7)
    assert sorted(first) == sorted(f"{tag}{i:02d}" for i in range(17))
    assert first == _pages(client, headers, user.id, tag, seed=7)
    assert first != _pages(client, headers, user.id, tag, seed=8)
    # Older apps send no seed: still one order across their pages.
    assert sorted(_pages(client, headers, user.id, tag, seed=None)) == sorted(first)
