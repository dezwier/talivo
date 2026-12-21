from unittest.mock import patch

import pytest

from app.crons.prefill_controls import run_with_cancel_poll
from app.crons.runner import _JOB_HANDLERS
from app.services.ai_model_service import current_model
from app.services.generation_models import using_model, writer
from app.services.llm_service import call_llm_json


@pytest.mark.parametrize("job,handler", [
    ("vocab_lemma", "vocab_lemma.run_prefill_job"),
    ("vocab_breakdown", "vocab_breakdown.run_prefill_job"),
    ("theory_card", "theory_card.run_cards_job"),
    ("theory_catalog", "theory_catalog.run_catalog_job"),
])
def test_scheduled_models_are_local_and_reach_worker_threads(job, handler):
    original = current_model("text")
    seen = []

    def run(**kwargs):
        result, cancelled = run_with_cancel_poll(lambda: False, lambda: (writer(job), current_model("text")))
        assert not cancelled
        seen.append(result)
        return 0

    with patch("app.crons.runner." + handler, side_effect=run):
        _JOB_HANDLERS[job]({"generation_model": "gpt-6-luna"})
    assert seen == [("gpt-6-luna", original if job == "vocab_breakdown" else "gpt-6-luna")]
    assert writer(job) is None and current_model("text") == original


def test_selection_only_overrides_requests_for_the_exact_job():
    with patch("app.services.llm_service.get_llm") as client:
        with using_model("theory_card", "gpt-6-luna"):
            call_llm_json("test", feature="theory_card")
            assert client.return_value.json.call_args.kwargs["model"] == "gpt-6-luna"
            call_llm_json("test", feature="theory_catalog")
            assert client.return_value.json.call_args.kwargs["model"] is None


def test_image_override_isolated_even_if_a_job_fails():
    original = current_model("image")
    text = current_model("text")
    with pytest.raises(RuntimeError), using_model("vocab_image", "gpt-image-2.5-sunburst"):
        assert current_model("image") == writer("vocab_image") == "gpt-image-2.5-sunburst"
        assert current_model("text") == text
        raise RuntimeError("cancelled")
    assert current_model("image") == original
    assert writer("vocab_image") is None
