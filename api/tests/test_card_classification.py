"""The AI's word-or-sentence verdict on a new card, and the question it leads to."""
import threading
from types import SimpleNamespace
from unittest.mock import MagicMock, patch

import pytest
from factories import (
    bearer,
    ensure_lang,
    ensure_script,
    make_admin,
    make_card,
    make_concept,
    make_topic,
    make_user,
)
from fastapi.testclient import TestClient
from lfd_llm import LLMError
from sqlalchemy import text
from sqlalchemy.exc import OperationalError
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import Concept, Lemma, LemmaScript, User
from app.services.lemma_service import classification
from app.services.lemma_service.classification import (
    classify_card_text,
    ensure_card_classified,
)
from app.services.lemma_service.generation_context import load_lemma_generation_context

CLASSIFY = "app.services.lemma_service.classification.classify_card_text"
CALL_LLM = "app.services.lemma_service.classification.call_llm_json"
SUGGESTIONS = "/api/v1/concepts/kind-suggestions"


def _new_card(kind: str, term: str = "dog", *, user: User | None = None, suggestion: str | None = None,
              pending: bool = True, **fields) -> int:
    """A card as the app creates it: waiting to be classified (or classified, with a suggestion)."""
    owner = user or make_user()
    with Session(engine) as session:
        concept = make_concept(session, user_id=owner.id, term=term, kind=kind, **fields)
        concept.needs_classification = pending
        concept.kind_suggestion = suggestion
        session.add(concept)
        session.commit()
        return concept.id


def _concept(concept_id: int) -> Concept:
    with Session(engine) as session:
        return session.get(Concept, concept_id)


def _context(concept_id: int):
    with Session(engine) as session:
        return load_lemma_generation_context(session, concept_id=concept_id, term="")


def _change(concept_id: int, **fields) -> None:
    with Session(engine) as session:
        concept = session.get(Concept, concept_id)
        for name, value in fields.items():
            setattr(concept, name, value)
        session.add(concept)
        session.commit()


# The verdict


@pytest.mark.parametrize("answer, pos", [
    ({"kind": "word", "pos": "noun"}, "noun"),
    ({"kind": "word", "pos": " Modal Verb "}, "modal verb"),
    ({"kind": "sentence", "pos": None}, None),
    ({"kind": "sentence"}, None),
])
def test_classify_card_text_reads_the_answer(answer, pos):
    with patch(CALL_LLM, return_value=(answer, {})) as llm:
        assert classify_card_text("dog", "The animal") == pos
    prompt = llm.call_args.args[0]
    assert "dog" in prompt and "The animal" in prompt


@pytest.mark.parametrize("answer", [
    {}, {"kind": "phrase", "pos": None}, {"kind": "word"}, {"kind": "word", "pos": "gerund"},
    {"kind": "word", "pos": 3}, {"kind": ["word"], "pos": "noun"}, ["word"],
])
def test_classify_card_text_refuses_junk(answer):
    with patch(CALL_LLM, return_value=(answer, {})), pytest.raises(ValueError):
        classify_card_text("dog", None)


# Classifying a card


def test_word_created_in_words_gets_a_pos_and_no_question():
    concept_id = _new_card("words")
    with patch(CLASSIFY, return_value="noun"):
        assert _context(concept_id).entry_kind == "word"
    concept = _concept(concept_id)
    assert (concept.word_type, concept.kind_suggestion, concept.needs_classification) == ("noun", None, False)


def test_sentence_created_in_words_is_flagged():
    concept_id = _new_card("words", "Where is the dog?")
    with patch(CLASSIFY, return_value=None):
        assert _context(concept_id).entry_kind == "sentence"
    concept = _concept(concept_id)
    assert (concept.word_type, concept.kind_suggestion, concept.kind) == (None, "sentences", "words")


def test_word_created_in_phrases_is_flagged_and_built_as_a_word():
    concept_id = _new_card("sentences", "run")
    with patch(CLASSIFY, return_value="verb"):
        context = _context(concept_id)
    assert (context.entry_kind, context.word_type) == ("word", "verb")
    concept = _concept(concept_id)
    assert (concept.word_type, concept.kind_suggestion, concept.kind) == ("verb", "words", "sentences")


def test_level_word_is_never_classified():
    concept_id = _new_card("words", pending=False, word_type="noun")
    with patch(CLASSIFY) as classify:
        assert _context(concept_id).word_type == "noun"
    classify.assert_not_called()


def test_part_of_speech_an_admin_set_first_is_kept_without_a_question():
    concept_id = _new_card("sentences", "run", word_type="noun")
    with patch(CLASSIFY) as classify:
        assert _context(concept_id).word_type == "noun"
    classify.assert_not_called()
    concept = _concept(concept_id)
    assert (concept.kind_suggestion, concept.needs_classification) == (None, False)


def test_part_of_speech_an_admin_sets_meanwhile_is_kept():
    concept_id = _new_card("sentences", "run")

    def classify(term, description):
        _change(concept_id, word_type="noun")
        return "verb"

    with patch(CLASSIFY, side_effect=classify):
        assert _context(concept_id).word_type == "noun"
    concept = _concept(concept_id)
    assert (concept.kind_suggestion, concept.needs_classification) == (None, False)


@pytest.mark.parametrize("pos, moved_from, moved_to", [("noun", "sentences", "words"), (None, "words", "sentences")])
def test_suggestion_is_against_the_kind_at_classification_time(pos, moved_from, moved_to):
    """Moved while the model was answering, to where the card belongs: nothing left to ask."""
    concept_id = _new_card(moved_from)

    def classify(term, description):
        _change(concept_id, kind=moved_to)
        return pos

    with patch(CLASSIFY, side_effect=classify):
        _context(concept_id)
    concept = _concept(concept_id)
    assert (concept.kind, concept.kind_suggestion, concept.needs_classification) == (moved_to, None, False)


def test_classified_once_for_many_languages():
    concept_id = _new_card("words")
    with patch(CLASSIFY, return_value="noun") as classify:
        for _ in range(2):
            with Session(engine) as session:
                ensure_card_classified(session, concept_id)
    assert classify.call_count == 1


@pytest.mark.skipif(engine.dialect.name != "postgresql", reason="advisory locks are Postgres only")
def test_parallel_languages_share_one_verdict():
    concept_id = _new_card("words")
    started, finish = threading.Event(), threading.Event()
    contexts = []

    def classify(term, description):
        started.set()
        finish.wait(10)
        return "noun"

    with patch(CLASSIFY, side_effect=classify) as mock:
        jobs = [threading.Thread(target=lambda: contexts.append(_context(concept_id))) for _ in range(4)]
        for job in jobs:
            job.start()
        assert started.wait(10)
        _change(concept_id, description="edited meanwhile")  # no lock on the row during the call
        finish.set()
        for job in jobs:
            job.join(10)
    assert mock.call_count == 1
    assert [context.word_type for context in contexts] == ["noun"] * 4


def test_no_transaction_is_open_during_the_call():
    concept_id = _new_card("words")
    with Session(engine) as session:
        def classify(term, description):
            assert not session.in_transaction()
            return "noun"

        with patch(CLASSIFY, side_effect=classify) as mock:
            load_lemma_generation_context(session, concept_id=concept_id, term="")
    mock.assert_called_once()
    assert _concept(concept_id).word_type == "noun"  # not the failure path


def _no_valid_json() -> LLMError:
    """What lfd-llm raises when the reply could not be parsed, also the second time."""
    error = LLMError("No valid JSON from the model")
    error.__cause__ = ValueError("not JSON")
    return error


@pytest.mark.parametrize("failure", [
    {"return_value": ({"kind": "word", "pos": "gerund"}, {})}, {"side_effect": _no_valid_json()},
])
def test_unusable_answer_does_not_block_or_repeat(failure):
    concept_id = _new_card("words")
    with patch(CALL_LLM, **failure) as llm:
        assert _context(concept_id).entry_kind == "sentence"
        assert _context(concept_id).entry_kind == "sentence"
    assert llm.call_count == 1
    concept = _concept(concept_id)
    assert (concept.word_type, concept.kind_suggestion, concept.needs_classification) == (None, None, False)


@pytest.mark.parametrize("error", [LLMError("Request timed out."), ConnectionError("no route")])
def test_provider_error_leaves_the_card_for_the_next_job(error):
    concept_id = _new_card("words")
    with patch(CALL_LLM, side_effect=error):
        assert _context(concept_id).entry_kind == "sentence"
    concept = _concept(concept_id)
    assert (concept.word_type, concept.kind_suggestion, concept.needs_classification) == (None, None, True)

    with patch(CALL_LLM, return_value=({"kind": "word", "pos": "noun"}, {})), Session(engine) as session:
        ensure_card_classified(session, concept_id)
    concept = _concept(concept_id)
    assert (concept.word_type, concept.kind_suggestion, concept.needs_classification) == ("noun", None, False)


def _database_error() -> OperationalError:
    return OperationalError("SELECT 1", {}, Exception("server closed the connection"))


@pytest.mark.parametrize("step", ["_needs_classification", "_classification_lock", "_store"])
def test_database_error_leaves_the_card_for_the_next_job(step):
    concept_id = _new_card("words")
    with patch(CLASSIFY, return_value="noun"), patch.object(classification, step, side_effect=_database_error()):
        assert _context(concept_id).entry_kind == "sentence"
    concept = _concept(concept_id)
    assert (concept.word_type, concept.kind_suggestion, concept.needs_classification) == (None, None, True)


def test_error_while_storing_is_rolled_back():
    """Nothing half-written is left in the session for the caller to commit."""
    concept_id = _new_card("words")
    with Session(engine) as session:
        with patch(CLASSIFY, return_value="noun"), patch.object(session, "add", side_effect=_database_error()):
            ensure_card_classified(session, concept_id)
        session.commit()
    concept = _concept(concept_id)
    assert (concept.word_type, concept.needs_classification) == (None, True)


def test_failed_unlock_is_only_logged():
    """The connection is dropped, not pooled: it could still hold the lock."""
    connection = MagicMock()
    connection.execute.side_effect = [None, _database_error()]  # lock, unlock
    bind = MagicMock()
    bind.dialect.name = "postgresql"
    bind.connect.return_value.__enter__.return_value = connection
    bind.connect.return_value.__exit__.return_value = False
    with classification._classification_lock(SimpleNamespace(get_bind=lambda: bind), 1):
        pass
    assert connection.execute.call_count == 2
    connection.invalidate.assert_called_once()


@pytest.mark.skipif(engine.dialect.name != "postgresql", reason="advisory locks are Postgres only")
def test_lock_connection_lost_during_the_call_keeps_the_verdict():
    concept_id = _new_card("words")

    def classify(term, description):
        with engine.connect() as connection:
            killed = connection.execute(text(
                "SELECT pg_terminate_backend(pid) FROM pg_locks WHERE locktype = 'advisory' AND objid = :id"
            ), {"id": concept_id}).all()
        assert len(killed) == 1
        return "noun"

    with patch(CLASSIFY, side_effect=classify):
        assert _context(concept_id).word_type == "noun"
    concept = _concept(concept_id)
    assert (concept.word_type, concept.needs_classification) == ("noun", False)


def test_card_deleted_meanwhile_does_not_fail():
    concept_id = _new_card("words")

    def classify(term, description):
        with Session(engine) as session:
            session.delete(session.get(Concept, concept_id))
            session.commit()
        return "noun"

    with patch(CLASSIFY, side_effect=classify), Session(engine) as session:
        ensure_card_classified(session, concept_id)
    assert _concept(concept_id) is None


def test_user_card_never_gets_a_level():
    user = make_user()
    with Session(engine) as session:
        deck_id = make_topic(session, owner=user, name="A1 Vocab", word_type="words").id
    concept_id = _new_card("words", user=user, topic_ids=[deck_id])
    with patch(CLASSIFY, return_value="noun"):
        _context(concept_id)
    assert _concept(concept_id).cefr is None


def test_batch_generation_classifies_first():
    """The batch path loads every context in one session; its language stays usable after that."""
    from app.services.lemma_service import generation_batch as batch

    with Session(engine) as session:
        ensure_lang(session, "lt", "Lithuanian")
        ensure_script(session, "lt")
    ids = [_new_card("words", "dog"), _new_card("words", "cat")]
    prompts = []

    def answer(prompt, **kwargs):
        prompts.append(prompt)
        return {"items": [{"id": i} for i in ids]}, {}

    with patch(CLASSIFY, return_value="noun") as classify, \
            patch.object(batch, "call_llm_json", side_effect=answer), \
            patch.object(batch, "validate_and_store_lemma", side_effect=lambda card, **kw: card):
        done, _ = batch.generate_lemmas_batched_sync("lt", [batch.BatchCard(i, "x") for i in ids])
    assert done == set(ids) and classify.call_count == 2
    assert len(prompts) == 1 and prompts[0].count("Part of speech: noun") == 2


def test_typing_a_lemma_does_not_classify(client: TestClient):
    """A person's own text never waits for the model; the card is classified when it generates."""
    user = make_user()
    concept_id = _new_card("words", user=user)
    with Session(engine) as session:
        ensure_script(session, "en")
    with patch(CLASSIFY) as classify:
        response = client.post(
            "/api/v1/lemmas",
            json={"concept_id": concept_id, "language_code": "en", "translation": "dog",
                  "script_texts": [{"script_code": "latin", "text": "dog"}]},
            headers=bearer(user),
        )
    assert response.status_code == 201, response.text
    classify.assert_not_called()
    assert _concept(concept_id).needs_classification is True


# The question


def _listed(client: TestClient, user: User) -> list[dict]:
    response = client.get(SUGGESTIONS, headers=bearer(user))
    assert response.status_code == 200, response.text
    return response.json()


def _answer(client: TestClient, user: User, concept_ids: list[int], accept: bool) -> int:
    response = client.post(f"{SUGGESTIONS}/answer", json={"concept_ids": concept_ids, "accept": accept},
                           headers=bearer(user))
    assert response.status_code == 200, response.text
    return response.json()["moved"]


def test_suggestions_survive_and_are_listed(client: TestClient):
    user, other = make_user(), make_user()
    concept_id = _new_card("words", "Where is the dog?", user=user)
    _new_card("words", "cat", user=user, pending=False)
    with patch(CLASSIFY, return_value=None):
        _context(concept_id)
    assert _listed(client, user) == [
        {"concept_id": concept_id, "term": "Where is the dog?", "kind": "words", "suggested_kind": "sentences"}
    ]
    assert _listed(client, other) == []
    assert client.get(SUGGESTIONS).status_code == 401


def test_suggestion_equal_to_the_current_kind_is_not_listed(client: TestClient):
    user = make_user()
    _new_card("words", user=user, pending=False, suggestion="words")
    assert _listed(client, user) == []


def test_accept_moves_decline_keeps(client: TestClient):
    user = make_user()
    with Session(engine) as session:
        ensure_script(session, "en", script_id=1)
        lemma_ids = [make_card(session, user_id=user.id, term=term).lemma_id for term in ("run", "dog")]
        session.commit()
        accepted, declined = (session.get(Lemma, lemma_id).concept_id for lemma_id in lemma_ids)
    for concept_id in (accepted, declined):
        _change(concept_id, kind="sentences", kind_suggestion="words")

    def lemma_rows():
        with Session(engine) as session:
            return [row.model_dump() for model in (Lemma, LemmaScript) for row in session.exec(select(model)).all()]

    before = lemma_rows()
    assert _answer(client, user, [accepted], True) == 1
    assert _answer(client, user, [declined], False) == 0
    assert [(c.kind, c.kind_suggestion) for c in map(_concept, (accepted, declined))] == [
        ("words", None), ("sentences", None)]
    assert lemma_rows() == before
    assert _listed(client, user) == []


@pytest.mark.parametrize("accept", [True, False])
def test_answer_clears_a_suggestion_that_is_already_the_kind(client: TestClient, accept: bool):
    user = make_user()
    concept_id = _new_card("words", user=user, pending=False, suggestion="words")
    assert _answer(client, user, [concept_id], accept) == 0
    concept = _concept(concept_id)
    assert (concept.kind, concept.kind_suggestion) == ("words", None)


@pytest.mark.parametrize("accept", [True, False])
def test_answer_skips_cards_that_are_not_the_callers_or_have_no_question(client: TestClient, accept: bool):
    admin, _ = make_admin()  # may move anyone's card, but is not asked about them
    others = _new_card("sentences", pending=False, suggestion="words")
    unasked = _new_card("sentences", user=admin, pending=False)
    own = _new_card("sentences", user=admin, pending=False, suggestion="words")
    assert _answer(client, admin, [others, unasked, own, own, 999999], accept) == int(accept)
    assert (_concept(others).kind, _concept(others).kind_suggestion) == ("sentences", "words")
    assert _concept(unasked).kind == "sentences"


def test_accept_leaves_a_card_in_a_level_deck_where_it_is(client: TestClient):
    """It cannot move; the question goes away and the other cards still move."""
    admin, _ = make_admin()
    with Session(engine) as session:
        level_id = make_topic(session, owner=admin, name="A1 Vocab", word_type="words", visibility="public").id
    in_level = _new_card("words", user=admin, pending=False, suggestion="sentences", topic_ids=[level_id])
    free = _new_card("words", user=admin, pending=False, suggestion="sentences")
    assert _answer(client, admin, [in_level, free], True) == 1
    assert [(c.kind, c.kind_suggestion) for c in map(_concept, (in_level, free))] == [
        ("words", None), ("sentences", None)]


def test_prompt_treats_the_card_text_as_data():
    prompt = classification.build_classify_prompt("{pos} {x}", None)
    assert prompt.endswith("Text: {pos} {x}")
