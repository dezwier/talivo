"""Heavy jobs on the lfd_jobs queue: the status the app polls, the worker handlers, card setup."""
from unittest.mock import patch

import pytest
from lfd_jobs.queue import JobFailed, queue_step
from sqlmodel import Session

from app.core.database import engine
from app.core.jobs import USER_QUEUE, jobs
from app.services import job_queue as jq
from app.services.card_setup_service import is_card_setup_active, register_card_setup
from app.worker import USER_HANDLERS, run_lemma


@pytest.mark.asyncio
async def test_lemma_job_status_has_the_same_shape_as_before():
    job_id = await jq.enqueue_lemma_job("huis", "nl", description="a house", concept_id=None)
    status = await jq.get_job_status(job_id)
    assert status["job_id"] == job_id and status["status"] == "pending"
    assert status["term"] == "huis" and status["target_language"] == "nl"
    assert set(status) >= {"created_at", "started_at", "completed_at", "result", "error"}
    batch = await jq.get_batch_status([job_id, "missing"])
    assert batch[0]["job_id"] == job_id and batch[1] == {"job_id": "missing", "status": "not_found"}


@pytest.mark.asyncio
async def test_grammar_breakdown_keeps_one_active_job():
    b = await jq.enqueue_grammar_breakdown_job(concept_id=1, lemma_id=2, explanation_language_code="en")
    assert await jq.enqueue_grammar_breakdown_job(concept_id=1, lemma_id=2, explanation_language_code="en") == b
    status = await jq.get_job_status(b)
    assert status["job_type"] == "grammar_breakdown" and status["lemma_id"] == 2


def test_a_queued_job_of_a_removed_kind_fails_without_stopping_the_worker():
    job_id = jobs.enqueue(
        "grammar_practice_quiz", {"args": {"catalog_id": 7, "model": None}, "info": {}}, queue=USER_QUEUE
    )
    assert queue_step(jobs, USER_HANDLERS)() is True
    job = jobs.get(job_id)
    assert job.status == "failed" and "no longer exists" in (job.error or "")


def test_worker_runs_a_lemma_job_and_moves_card_setup_on():
    import asyncio

    job_id = asyncio.run(jq.enqueue_lemma_job("boom", "en", concept_id=4242))
    asyncio.run(register_card_setup(
        concept_id=4242, user_id=1, lemma_job_entries=[(job_id, "en")], charge_quota_on_success=False,
    ))
    assert is_card_setup_active(4242)

    async def fake_generation(**kwargs):
        return {"id": 1, "term": kwargs["term"]}, None

    seen = []

    async def finished(concept_id, finished_job_id):
        seen.append((concept_id, finished_job_id, jobs.get(finished_job_id).status))

    with patch("app.services.lemma_service.generation_queue.run_lemma_generation", fake_generation), patch(
        "app.services.card_setup_service.on_lemma_job_finished", finished
    ):
        assert queue_step(jobs, USER_HANDLERS)() is True
    status = asyncio.run(jq.get_job_status(job_id))
    assert status["status"] == "completed" and status["result"] == {"id": 1, "term": "boom"}
    assert seen == [(4242, job_id, "completed")]  # card setup sees the finished job


def test_failed_lemma_generation_fails_the_job_without_retry():
    job_id = jobs.enqueue("lemma", {"args": {"term": "x", "target_language": "en"}, "info": {}})
    job = jobs.claim(["default"])

    async def failing(**kwargs):
        return None, "LLM said no"

    with patch("app.services.lemma_service.generation_queue.run_lemma_generation", failing):
        with pytest.raises(JobFailed):
            run_lemma(job)
    failed = jobs.get(job_id)
    assert failed.status == "failed" and failed.error == "LLM said no"


def test_card_setup_state_is_shared_through_the_database():
    import asyncio

    from app.models.card_setup_state import CardSetupState

    asyncio.run(register_card_setup(
        concept_id=5151, user_id=1, lemma_job_entries=[("j", "en")], charge_quota_on_success=False,
    ))
    with Session(engine) as session:
        row = session.get(CardSetupState, 5151)
        assert row is not None and row.data["lemma_jobs"] == {"en": "j"}


@pytest.mark.parametrize("setup_active, charged", [(True, 0), (False, 1)])
def test_lemma_regeneration_charges_quota_but_a_new_cards_languages_do_not(setup_active, charged):
    """A new card is charged once when its setup finishes; a lemma made on its own charges whoever
    asked for it (not the card's owner) once. The worker must not add a charge per extra language
    while setup runs."""
    import asyncio

    from factories import learn_in, make_card, make_user

    from app.services.lemma_service import generation_queue as gq

    with Session(engine) as session:
        user = make_user(session)
        learn_in(session, user)
        concept_id = make_card(session, user_id=user.id, term="huis").lemma.concept_id
        asker_id = make_user(session, prefix="asker").id
        session.commit()
    charges = []
    stub = {"ipa": None, "description": "d", "entry_kind": "word", "lemma_word": "huis"}
    with patch.object(gq, "call_llm_json", return_value=(stub, {})), \
            patch.object(gq, "validate_llm_lemma_data", side_effect=lambda data, *a, **k: data), \
            patch.object(gq, "validate_and_collect_script_texts", return_value=({"latn": "huis"}, "latn")), \
            patch.object(gq, "create_or_update_lemma_from_llm_data", return_value=None), \
            patch.object(gq, "log_concept_creation_for_quota", lambda _s, uid: charges.append(uid)), \
            patch("app.services.card_setup_service.is_card_setup_active", return_value=setup_active):
        result, error = asyncio.run(
            gq.run_lemma_generation("huis", "en", concept_id=concept_id, user_id=asker_id)
        )
    assert error is None and result["term"] == "huis"
    assert charges == [asker_id] * charged
