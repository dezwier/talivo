"""The batched lemma prompt and the split of its answer."""
from app.services.lemma_service.generation_batch import (
    build_batch_prompt,
    split_batch_answer,
)
from app.services.lemma_service.generation_context import LemmaGenerationContext
from app.services.prompt_service import build_lemma_static_user_prefix


def test_batch_prompt_states_rules_once_and_lists_every_card():
    contexts = [
        (11, LemmaGenerationContext(term="outside", description="not inside something")),
        (12, LemmaGenerationContext(term="for", description="intended for somebody")),
    ]
    prompt = build_batch_prompt("RULES", contexts, "lt")
    assert prompt.count("RULES") == 1
    assert "### item 11" in prompt and "### item 12" in prompt
    assert prompt.index("### item 11") < prompt.index("### item 12")
    assert "outside" in prompt and "intended for somebody" in prompt


def test_word_batch_shares_dictionary_rules_and_preserves_each_sense():
    prefix = build_lemma_static_user_prefix(
        target_language="fr",
        scripts=[{"script_code": "latin", "script_name": "Latin", "is_default": True}],
        entry_kind="word",
        word_types={"noun"},
        has_gender=True,
        has_multiple_articles=True,
    )
    items = [
        (1, LemmaGenerationContext(term="bank", word_type="noun", description="financial institution")),
        (2, LemmaGenerationContext(term="bank", word_type="noun", description="edge of a river")),
    ]
    prompt = build_batch_prompt(prefix, items, "fr")
    assert prompt.count("MUST contain the translated headword") == 1
    assert prompt.count("Headword: bank") == 2
    assert "financial institution" in prompt and "edge of a river" in prompt
    assert '"article"' in prefix and '"gender"' in prefix
    assert "se souvenir" not in prefix
    assert "grammar explanation" not in prompt


def test_split_batch_answer_keys_cards_by_id_and_drops_broken_entries():
    answer = {"items": [
        {"id": 11, "description": "a"},
        {"id": "12", "description": "b"},
        {"description": "no id"},
        {"id": "x"},
        "not a card",
        {"id": 11, "description": "duplicate"},
    ]}
    cards = split_batch_answer(answer)
    assert cards == {11: {"description": "a"}, 12: {"description": "b"}}


def test_split_batch_answer_without_items_is_empty():
    assert split_batch_answer({"scripts": []}) == {}
    assert split_batch_answer(None) == {}


def test_each_chunk_gets_only_its_pos_rules_without_extra_calls(client, monkeypatch):
    from factories import ensure_lang, ensure_script
    from sqlmodel import Session

    from app.core.database import engine
    from app.models.models import Concept
    from app.services.lemma_service import generation_batch as batch

    with Session(engine) as session:
        ensure_lang(session, "lt", "Lithuanian")
        ensure_script(session, "lt")
        concepts = [
            Concept(term=term, word_type=pos)
            for term, pos in [("dog", "noun"), ("cat", "noun"), ("eat", "verb"), ("drink", "verb")]
        ]
        session.add_all(concepts)
        session.commit()
        cards = [batch.BatchCard(c.id, c.term) for c in concepts]

    prompts = []

    def capture(prompt, **kwargs):
        prompts.append(prompt)
        return {"items": []}, {}

    monkeypatch.setattr(batch, "call_llm_json", capture)
    batch.generate_lemmas_batched_sync("lt", cards, batch_size=2, parallel_calls=1)
    nouns, verbs = prompts[:2]  # the rest is the retry of what these left out
    assert nouns.count("nominative plural") == 1 and "perfective" not in nouns
    assert verbs.count("3rd person present") == 1 and "genitive" not in verbs


def _lithuanian_cards(n):
    from factories import ensure_lang, ensure_script
    from sqlmodel import Session

    from app.core.database import engine
    from app.models.models import Concept
    from app.services.lemma_service.generation_batch import BatchCard

    with Session(engine) as session:
        ensure_lang(session, "lt", "Lithuanian")
        ensure_script(session, "lt")
        concepts = [Concept(term=f"word {i}", word_type="noun") for i in range(n)]
        session.add_all(concepts)
        session.commit()
        return [BatchCard(c.id, c.term) for c in concepts]


def _ids(prompt):
    import re

    return [int(i) for i in re.findall(r"^### item (\d+)$", prompt, re.M)]


def test_a_failed_batch_is_retried_in_small_groups(client, monkeypatch):
    from app.services import batch_calls
    from app.services.lemma_service import generation_batch as batch

    cards = _lithuanian_cards(12)
    calls = []

    def answer(prompt, **kwargs):
        ids = _ids(prompt)
        calls.append((ids, kwargs["timeout_s"]))
        if len(ids) == 12:
            raise TimeoutError("Request timed out.")
        return {"items": [{"id": i} for i in ids]}, {"model_name": "m"}

    monkeypatch.setattr(batch, "call_llm_json", answer)
    monkeypatch.setattr(batch, "validate_and_store_lemma", lambda card, **kw: card)
    done, usage = batch.generate_lemmas_batched_sync("lt", cards)
    assert done == {c.concept_id for c in cards}
    assert sorted(len(ids) for ids, _ in calls) == [2, 5, 5, 12]
    assert {t for _, t in calls} == {batch_calls.BATCH_TIMEOUT_S}
    assert usage["llm_calls"] == 3


def test_one_left_out_card_is_left_to_the_one_card_path(client, monkeypatch):
    from app.services.lemma_service import generation_batch as batch

    cards = _lithuanian_cards(4)
    calls = []

    def answer(prompt, **kwargs):
        calls.append(_ids(prompt))
        return {"items": [{"id": i} for i in calls[-1][:-1]]}, {}

    monkeypatch.setattr(batch, "call_llm_json", answer)
    monkeypatch.setattr(batch, "validate_and_store_lemma", lambda card, **kw: card)
    done, _ = batch.generate_lemmas_batched_sync("lt", cards)
    assert len(calls) == 1 and len(done) == 3


def test_a_cancelled_run_starts_no_retry(client, monkeypatch):
    from app.services.lemma_service import generation_batch as batch

    cards = _lithuanian_cards(6)
    calls = []

    def fail(prompt, **kwargs):
        calls.append(prompt)
        raise TimeoutError("Request timed out.")

    monkeypatch.setattr(batch, "call_llm_json", fail)
    done, _ = batch.generate_lemmas_batched_sync("lt", cards, should_stop=lambda: bool(calls))
    assert len(calls) == 1 and done == set()
