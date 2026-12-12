"""The batched lemma prompt and the split of its answer."""
from app.services.lemma_service.generation_batch import build_batch_prompt, split_batch_answer
from app.services.lemma_service.generation_context import LemmaGenerationContext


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
