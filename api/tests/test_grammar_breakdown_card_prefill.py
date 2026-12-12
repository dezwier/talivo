"""Tests for background grammar breakdown prefill after lemma creation."""
import time
from unittest.mock import MagicMock, patch

import pytest
from factories import ensure_lang, make_user
from sqlmodel import Session

from app.core.database import engine
from app.models.enums import LemmaEntryKind
from app.models.models import Concept, Lemma
from app.services.grammar_breakdown_service.card_prefill import (
    prefill_grammar_breakdowns_for_lemma_owner,
    schedule_grammar_breakdown_prefill,
)
from app.services.grammar_breakdown_service.service import get_or_create_breakdown


@pytest.fixture
def nl_language(client):
    """Ensure nl exists for lemma FK."""
    with Session(engine) as session:
        ensure_lang(session, "nl", "Dutch")


@pytest.mark.usefixtures("client", "nl_language")
def test_prefill_calls_get_or_create_for_native_explanations_only():
    """Only owner's native is used for explanation language (not lang_learning)."""
    with Session(engine) as session:
        owner = make_user(session, lang_native="en", lang_learning="fr")
        concept = Concept(user_id=owner.id, term="water")
        session.add(concept)
        session.commit()
        session.refresh(concept)

        lemma = Lemma(
            concept_id=concept.id,
            language_code="nl",
            entry_kind=LemmaEntryKind.WORD,
            status="active",
            source="test",
        )
        session.add(lemma)
        session.commit()
        session.refresh(lemma)
        lemma_id = lemma.id

    assert lemma_id is not None

    mock_fn = MagicMock(return_value=[{"feature": "x", "explanation": "y"}])
    with patch(
        "app.services.grammar_breakdown_service.card_prefill.get_or_create_breakdown",
        mock_fn,
    ):
        prefill_grammar_breakdowns_for_lemma_owner(lemma_id)

    assert mock_fn.call_count == 1
    assert mock_fn.call_args[1]["explanation_language_code"] == "en"


@pytest.mark.usefixtures("client", "nl_language")
def test_prefill_skips_when_lemma_language_equals_native():
    """No prefill when phrase language and native explanation language are the same ISO code."""
    with Session(engine) as session:
        owner = make_user(session, lang_native="nl", lang_learning="nl")
        concept = Concept(user_id=owner.id, term="lucht")
        session.add(concept)
        session.commit()
        session.refresh(concept)

        lemma = Lemma(
            concept_id=concept.id,
            language_code="nl",
            entry_kind=LemmaEntryKind.WORD,
            status="active",
            source="test",
        )
        session.add(lemma)
        session.commit()
        session.refresh(lemma)
        lemma_id = lemma.id

    mock_fn = MagicMock(return_value=[{"feature": "x", "explanation": "y"}])
    with patch(
        "app.services.grammar_breakdown_service.card_prefill.get_or_create_breakdown",
        mock_fn,
    ):
        prefill_grammar_breakdowns_for_lemma_owner(lemma_id)

    mock_fn.assert_not_called()


@pytest.mark.usefixtures("client")
def test_prefill_no_ops_when_lemma_missing():
    mock_fn = MagicMock()
    with patch(
        "app.services.grammar_breakdown_service.card_prefill.get_or_create_breakdown",
        mock_fn,
    ):
        prefill_grammar_breakdowns_for_lemma_owner(999999999)
    mock_fn.assert_not_called()


@pytest.mark.usefixtures("client", "nl_language")
def test_schedule_starts_thread_that_invokes_prefill():
    with Session(engine) as session:
        owner = make_user(session, lang_native="de", lang_learning="it")
        concept = Concept(user_id=owner.id, term="wind")
        session.add(concept)
        session.commit()
        session.refresh(concept)

        lemma = Lemma(
            concept_id=concept.id,
            language_code="nl",
            entry_kind=LemmaEntryKind.WORD,
            status="active",
            source="test",
        )
        session.add(lemma)
        session.commit()
        session.refresh(lemma)
        lemma_id = lemma.id

    mock_fn = MagicMock(return_value=[{"feature": "x", "explanation": "y"}])
    with patch(
        "app.services.grammar_breakdown_service.card_prefill.get_or_create_breakdown",
        mock_fn,
    ):
        schedule_grammar_breakdown_prefill(lemma_id)
        deadline = time.monotonic() + 5.0
        while mock_fn.call_count < 1 and time.monotonic() < deadline:
            time.sleep(0.05)

    assert mock_fn.call_count == 1
    assert mock_fn.call_args[1]["explanation_language_code"] == "de"


@pytest.mark.usefixtures("client")
def test_get_or_create_rejects_when_lemma_language_equals_explanation_language():
    """Phrase and explanation languages must differ (learning lemma + native explanations)."""
    with Session(engine) as session:
        owner = make_user(session, lang_native="en", lang_learning="fr")
        concept = Concept(user_id=owner.id, term="hello")
        session.add(concept)
        session.commit()
        session.refresh(concept)
        lemma = Lemma(
            concept_id=concept.id,
            language_code="en",
            entry_kind=LemmaEntryKind.WORD,
            status="active",
            source="test",
        )
        session.add(lemma)
        session.commit()
        session.refresh(lemma)
        lemma_id = int(lemma.id)

    with Session(engine) as session:
        with pytest.raises(ValueError, match="must differ"):
            get_or_create_breakdown(
                session=session,
                lemma_id=lemma_id,
                explanation_language_code="en",
            )


@pytest.mark.usefixtures("client", "nl_language")
def test_get_or_create_asks_again_after_an_empty_answer_and_sends_the_meaning():
    from factories import ensure_script

    from app.models.models import LemmaScript

    with Session(engine) as session:
        script_id = ensure_script(session, "nl")
        ensure_script(session, "en", code="latin")
        owner = make_user(session, lang_native="en", lang_learning="nl")
        concept = Concept(user_id=owner.id, term="bank", description="a long seat for several people")
        session.add(concept)
        session.commit()
        session.refresh(concept)
        lemma = Lemma(concept_id=concept.id, language_code="nl", entry_kind=LemmaEntryKind.WORD,
                      status="active", source="test")
        session.add(lemma)
        session.commit()
        session.refresh(lemma)
        session.add(LemmaScript(lemma_id=lemma.id, script_id=script_id, text="bank"))
        session.commit()
        lemma_id = int(lemma.id)

    answers = [
        ({"notes": []}, {"model_name": "m"}),
        ({"notes": [{"feature": "Two meanings", "explanation": "Also a bank for money."}]}, {"model_name": "m"}),
    ]
    with patch("app.services.grammar_breakdown_service.service.call_llm_json", side_effect=answers) as llm:
        with Session(engine) as session:
            items = get_or_create_breakdown(session=session, lemma_id=lemma_id, explanation_language_code="en")
            session.commit()
    assert llm.call_count == 2
    assert items == [{"feature": "Two meanings", "explanation": "Also a bank for money."}]
    assert "Meaning (English): bank - a long seat" in llm.call_args.kwargs["prompt"]
