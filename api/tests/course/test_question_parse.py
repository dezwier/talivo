"""One model question of a theory card: mcq, match, order and close, as stored."""
from app.services.course_service.card_store import payload_from_question
from app.services.course_service.question_parse import parse_question


def _mcq(qid="q-mcq", kind=None):
    item = {
        "id": qid,
        "type": "mcq",
        "prompt": "Which Italian article is feminine singular?",
        "explain": "la marks feminine singular.",
        "choices": [
            {"id": "a", "text": "il"},
            {"id": "b", "text": "la"},
            {"id": "c", "text": "i"},
            {"id": "d", "text": "gli"},
        ],
        "correct_id": "b",
    }
    if kind is not None:
        item["kind"] = kind
    return item


def _match(qid="q-match"):
    return {
        "id": qid,
        "type": "match",
        "prompt": "Match each article with its use.",
        "pairs": [
            {"left": "il", "right": "masculine singular"},
            {"left": "la", "right": "feminine singular"},
            {"left": "i", "right": "masculine plural"},
        ],
    }


def _order(qid="q-order"):
    return {
        "id": qid,
        "type": "order",
        "prompt": "Put the words in Italian order.",
        "tokens": ["la", "casa", "grande"],
        "correct": ["la", "casa", "grande"],
    }


def _close(qid="q-close", sentence="___ casa è grande.", correct="La", kind=None):
    item = {"id": qid, "type": "close", "prompt": "Complete.", "sentence": sentence, "correct": correct}
    if kind is not None:
        item["kind"] = kind
    return item


def _parse(item, seen=None):
    return parse_question(item, seen_ids=set() if seen is None else seen)


def test_parses_each_type_with_its_kind():
    mcq, match, order, close = (_parse(q) for q in (_mcq(), _match(), _order(), _close()))
    assert [q["type"] for q in (mcq, match, order, close)] == ["mcq", "match", "order", "close"]
    assert [q["kind"] for q in (mcq, match, order, close)] == ["theory", "theory", "practice", "practice"]
    assert mcq["correct_id"] == "b" and {c["id"] for c in mcq["choices"]} == {"a", "b", "c", "d"}
    assert len(match["pairs"]) == 3
    assert order["tokens"] == ["la", "casa", "grande"]
    assert close == {
        "id": "q-close", "type": "close", "kind": "practice", "prompt": "Complete.", "explain": "",
        "sentence": "___ casa è grande.", "correct": "La",
    }
    assert "chapter" not in mcq


def test_kind_given_or_by_type():
    assert _parse(_mcq(kind="practice"))["kind"] == "practice"
    assert _parse(_mcq(kind="other"))["kind"] == "theory"
    assert _parse(_close(kind="theory"))["kind"] == "practice"  # a close is always practice


def test_mcq_choices_are_shuffled(monkeypatch):
    monkeypatch.setattr(
        "app.services.course_service.question_parse.random.shuffle", lambda items: items.reverse()
    )
    assert [c["id"] for c in _parse(_mcq())["choices"]] == ["d", "c", "b", "a"]


def test_drops_broken_close():
    assert _parse(_close(sentence="la casa è grande.")) is None  # no blank
    assert _parse(_close(sentence="___ casa è ___ grande.")) is None  # two blanks
    assert _parse(_close(correct="")) is None
    assert _parse(_close(correct=["La"])) is None


def test_drops_broken_and_duplicate_questions():
    seen: set[str] = set()
    assert _parse(_mcq(qid="keep"), seen) is not None
    assert _parse({**_mcq(qid="keep"), "prompt": "duplicate id"}, seen) is None
    assert seen == {"keep"}
    assert _parse({"id": "bad", "type": "cloze", "prompt": "Fill in."}) is None
    assert _parse({**_mcq(), "prompt": ""}) is None
    assert _parse({**_mcq(), "correct_id": "z"}) is None
    assert _parse({**_mcq(), "choices": _mcq()["choices"][:3]}) is None
    assert _parse({**_match(), "pairs": _match()["pairs"][:2]}) is None
    assert _parse({**_order(), "correct": ["la", "grande", "rossa"]}) is None
    assert _parse("not a question") is None


def test_payload_keeps_the_type_fields():
    assert payload_from_question(_parse(_close())) == {"sentence": "___ casa è grande.", "correct": "La"}
    assert set(payload_from_question(_parse(_mcq()))) == {"choices", "correct_id"}


def test_a_prompt_that_points_at_its_card_is_dropped():
    # In a quiz the card is out of sight: "this pattern" names nothing.
    for prompt in (
        "Which ending is used for one person you address in this pattern?",
        "Which form follows this rule?",
        "What does the card above say about `tu`?",
        "Welke uitgang hoort bij dit patroon?",
        "Welche Endung passt zu dieser Regel?",
    ):
        item = _mcq()
        item["prompt"] = prompt
        assert parse_question(item, seen_ids=set()) is None, prompt


def test_a_prompt_that_names_its_subject_is_kept():
    for prompt in (
        "Which present ending do `-yti` verbs like `rašyti` take for `tu`?",
        "Which word in this sentence is the object?",
        "Which is correct?",
    ):
        item = _mcq()
        item["prompt"] = prompt
        assert parse_question(item, seen_ids=set()) is not None, prompt


def test_the_card_rules_tell_the_writer_to_name_the_subject():
    from app.services.course_service.card_prompt import CARD_PROMPT

    rules = " ".join(CARD_PROMPT.split())
    assert 'no "this pattern"' in rules
    assert "between questions of other cards" in rules
