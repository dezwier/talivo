"""Theory card images: the prompt, storing, the work queue and the nightly job (the image model is faked)."""
import io
from types import SimpleNamespace

from factories import ensure_lang, make_user
from fastapi.testclient import TestClient
from PIL import Image
from sqlmodel import Session

from app.core.database import engine
from app.core.jobs import admin_jobs
from app.crons.jobs import theory_images as job
from app.crons.summary import take_run_summary
from app.models.models import TheoryCard
from app.services.course_service import image as img
from app.services.course_service.card_prompt import SAMPLE_CARD
from app.services.course_service.content import parse_card_content
from app.services.course_service.queue import image_candidates
from app.services.image_service.prompting import _IMAGE_SOURCE_DELIM, build_image_static_user_prefix
from app.services.image_service.versions import local_asset_file

QUEUE_MODEL = "app.services.course_service.queue.current_model"
RUNS = "/api/v1/admin/cron-runs"


_USAGE = SimpleNamespace(input_tokens=0, output_tokens=0, tokens=0, cached_tokens=0, cost_usd=0.04, model=None)


def _png() -> bytes:
    buf = io.BytesIO()
    Image.new("RGB", (8, 8), "red").save(buf, format="PNG")
    return buf.getvalue()


class _FakeLLM:
    def __init__(self, fail_calls=()):
        self.prompts: list[str] = []
        self.fail_calls = fail_calls

    def image(self, prompt, **kwargs):
        self.prompts.append(prompt)
        assert kwargs["feature"] == "theory_image" and kwargs["size"] == "1024x1024"
        if len(self.prompts) in self.fail_calls:
            raise RuntimeError("image model down")
        return SimpleNamespace(value=_png(), usage=_USAGE)


def _fake(monkeypatch, **kwargs) -> _FakeLLM:
    llm = _FakeLLM(**kwargs)
    monkeypatch.setattr(img, "get_llm", lambda: llm)
    monkeypatch.setattr(img, "current_model", lambda kind: "img-model")
    monkeypatch.setattr(img, "object_storage_enabled", lambda: False)
    monkeypatch.setattr(QUEUE_MODEL, lambda kind: "img-model")
    return llm


def _card(session, step, *, content=True, image_model=None, learning="it") -> int:
    card = TheoryCard(
        native_language_code="en", learning_language_code=learning, generation=1, step=step,
        name=f"syntax.{learning}.s{step}", cefr="A1", scope="s", example="e", catalog_llm_model="m",
        content=dict(SAMPLE_CARD) if content else None, card_llm_model="m" if content else None,
        image_path=f"/assets/theory/{step}/x.webp" if image_model else None,
        image_mtime=1 if image_model else None, image_model=image_model,
    )
    session.add(card)
    session.commit()
    return card.id


def _users(session, learning="it") -> None:
    ensure_lang(session, "en", "English")
    ensure_lang(session, learning, "Italian")
    make_user(session, lang_native="en", lang_learning=learning)


def test_image_prompt_is_the_word_card_prompt_with_the_visual():
    content = parse_card_content(dict(SAMPLE_CARD))
    prompt = img.theory_image_prompt(content)
    assert prompt.startswith(build_image_static_user_prefix() + _IMAGE_SOURCE_DELIM)
    assert "Scene to show:" in prompt and content.visual in prompt
    assert "NO TEXT" in prompt and "about 4 cm wide" in prompt
    assert "{visual}" not in prompt


def test_generate_card_image_stores_and_records(monkeypatch):
    _fake(monkeypatch)
    with Session(engine) as session:
        _users(session)
        card = session.get(TheoryCard, _card(session, 1))
        usage = img.generate_card_image(session, card)
        session.commit()
        path = img.theory_image_path(card.id, "img-model")
        assert local_asset_file(path).read_bytes()[:4] == b"RIFF"
        assert (card.image_path, card.image_model) == (path, "img-model")
        assert card.image_mtime and usage["images_generated"] == 1
        assert path in img.image_url(card) and "v=" in img.image_url(card)
        assert img.image_url(session.get(TheoryCard, _card(session, 2))) is None


def test_generate_card_image_uses_object_storage(monkeypatch):
    _fake(monkeypatch)
    puts: list[tuple] = []
    monkeypatch.setattr(img, "object_storage_enabled", lambda: True)
    monkeypatch.setattr(img, "put_public_bytes", lambda path, data, ctype: puts.append((path, ctype)))
    with Session(engine) as session:
        _users(session)
        card = session.get(TheoryCard, _card(session, 7))
        path = img.theory_image_path(card.id, "img-model")
        local_asset_file(path).unlink(missing_ok=True)
        img.generate_card_image(session, card)
        assert puts == [(path, "image/webp")]
        assert not local_asset_file(path).exists()
        assert card.image_path == path


def test_generate_card_image_needs_content(monkeypatch):
    _fake(monkeypatch)
    with Session(engine) as session:
        _users(session)
        card = session.get(TheoryCard, _card(session, 1, content=False))
        try:
            img.generate_card_image(session, card)
        except ValueError:
            return
        raise AssertionError("expected ValueError")


def test_image_candidates(monkeypatch):
    monkeypatch.setattr(QUEUE_MODEL, lambda kind: "new")
    with Session(engine) as session:
        _users(session)
        empty = _card(session, 1, content=False)
        older = _card(session, 2, image_model="old")
        missing = _card(session, 3)
        current = _card(session, 4, image_model="new")
        also_missing = _card(session, 5)
        ids = image_candidates(session)
        assert ids == [missing, also_missing]
        assert empty not in ids and older not in ids and current not in ids
        assert image_candidates(session, rerun=True) == [missing, also_missing, older]
        assert image_candidates(session, natives=["nl"]) == []


def test_images_job_survives_a_failure(monkeypatch):
    llm = _fake(monkeypatch, fail_calls=(2,))
    with Session(engine) as session:
        _users(session)
        ids = [_card(session, step) for step in (1, 2, 3)]
    assert job.run_images_job() == 0
    assert len(llm.prompts) == 3
    with Session(engine) as session:
        assert [session.get(TheoryCard, i).image_path is not None for i in ids] == [True, False, True]
    assert "made 2, failed 1" in take_run_summary()


def test_images_job_respects_ids_and_max(monkeypatch):
    _fake(monkeypatch)
    with Session(engine) as session:
        _users(session)
        ids = [_card(session, step) for step in (1, 2, 3)]
    seen: list[int] = []
    monkeypatch.setattr(job, "generate_card_image", lambda s, card: seen.append(card.id) or {})
    assert job.run_images_job(ids=[ids[2], ids[0], ids[1]], max_images=2) == 0
    assert seen == [ids[2], ids[0]]
    seen.clear()
    done: list[bool] = []
    assert job.run_items_job([ids[1]], on_item=done.append) == 0 and seen == [ids[1]] and done == [True]
    seen.clear()
    assert job.run_images_job(pairs=["nl-it"]) == 0 and seen == []
    assert job.run_images_job(pairs=["en-it"], max_images=1) == 0 and seen == [ids[0]]


def test_admin_run_type_theory_images(client: TestClient, admin_user, monkeypatch):
    monkeypatch.setattr(QUEUE_MODEL, lambda kind: "img-model")
    with Session(engine) as session:
        _users(session)
        ids = [_card(session, 1), _card(session, 2, image_model="img-model"), _card(session, 3, content=False)]
    run = client.post(RUNS, json={"job_type": "theory_images", "max_items": 10}, headers=admin_user[1])
    assert run.status_code == 200, run.text
    body = run.json()
    assert body["job_type"] == "theory_images" and body["candidate_count"] == 1
    assert admin_jobs.get(body["id"]).payload["items"] == [[ids[0]]]
    admin_jobs.cancel(body["id"], force=True)


def test_failed_images_go_last_and_are_noted(monkeypatch):
    from datetime import datetime, timedelta

    _fake(monkeypatch, fail_calls=(1,))
    with Session(engine) as session:
        _users(session)
        ids = [_card(session, step) for step in (1, 2, 3)]
        assert image_candidates(session) == ids
    assert job.run_images_job() == 0
    with Session(engine) as session:
        cards = [session.get(TheoryCard, i) for i in ids]
        assert cards[0].image_failed_at is not None and cards[0].image_path is None
        assert [c.image_failed_at for c in cards[1:]] == [None, None]
        cards[1].image_path = None  # pretend the second one is still to make
        cards[1].image_failed_at = datetime.utcnow() - timedelta(days=8)  # an old failure counts no more
        session.add(cards[1])
        session.commit()
        assert image_candidates(session) == [ids[1], ids[0]]
    assert job.run_images_job(ids=[ids[0]]) == 0
    with Session(engine) as session:
        card = session.get(TheoryCard, ids[0])
        assert card.image_path is not None and card.image_failed_at is None


def test_admin_run_skips_current_images_and_cards_without_content(monkeypatch):
    _fake(monkeypatch)
    with Session(engine) as session:
        _users(session)
        ids = [_card(session, 1, image_model="img-model"), _card(session, 2, content=False),
               _card(session, 3, image_model="old"), _card(session, 4)]
    seen: list[int] = []
    monkeypatch.setattr(job, "generate_card_image", lambda s, card: seen.append(card.id) or {})
    done: list[bool] = []
    assert job.run_items_job(ids, on_item=done.append) == 0
    assert seen == [ids[2], ids[3]] and done == [True] * 4
    assert "skipped 2" in take_run_summary()
    seen.clear()
    assert job.run_images_job(max_images=0) == 0 and seen == []
