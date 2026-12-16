"""Theory card content: limits, parsing, printable questions."""
from datetime import datetime

import pytest

from app.models.models import TheoryQuestion
from app.schemas.course import TheoryCardContent
from app.services.course_service.content import CardContentError, front_chars, parse_card_content
from app.services.course_service.naming import card_category, card_topic
from app.services.course_service.printable import is_printable, print_questions


def table_card(**over):
    data = {
        "title": "The definite article",
        "rule": "Use 'der', 'die' or 'das' by gender.",
        "table": {"header": ["Gender", "Article"], "rows": [["masc.", "der"], ["fem.", "die"]]},
        "examples": [],
        "visual": "A friendly door with three signs.",
    }
    data.update(over)
    return data


def examples_card(**over):
    data = {
        "title": "Greetings",
        "rule": "Say hallo to greet.",
        "examples": [{"text": "Hallo!", "translation": "Hello!"}],
        "visual": "Two people waving.",
    }
    data.update(over)
    return data


def problems_of(data):
    with pytest.raises(CardContentError) as exc:
        parse_card_content(data)
    return exc.value.problems


def test_parse_valid_table_card():
    assert isinstance(parse_card_content(table_card()), TheoryCardContent)


def test_parse_valid_examples_card():
    assert isinstance(parse_card_content(examples_card()), TheoryCardContent)


def test_parse_reports_every_problem():
    data = table_card(
        title="t" * 33,
        rule="r" * 141,
        table={"header": ["a", "b"], "rows": [["x" * 15, "y"], ["a", "b"], ["a", "b"], ["a", "b"]]},
    )
    del data["visual"]
    text = " | ".join(problems_of(data))
    for part in ("title", "rule", "rows", "cell", "visual"):
        assert part in text


def test_table_xor_examples():
    neither = examples_card(examples=[])
    assert any("table or examples" in p for p in problems_of(neither))
    both = table_card(examples=[{"text": "a", "translation": "b"}])
    assert any("table or examples" in p for p in problems_of(both))


def test_examples_count_and_length():
    assert problems_of(examples_card(examples=[]))
    three = [{"text": "a", "translation": "b"}] * 3
    assert any("examples" in p for p in problems_of(examples_card(examples=three)))
    long_text = [{"text": "a" * 46, "translation": "b"}]
    assert any("45" in p for p in problems_of(examples_card(examples=long_text)))
    assert any("200" in p for p in problems_of(examples_card(visual="v" * 201)))


def test_front_too_long():
    data = examples_card(
        title="t" * 32,
        rule="r" * 140,
        examples=[
            {"text": "a" * 45, "translation": "b" * 55},
            {"text": "c" * 20, "translation": "d" * 8},
        ],
    )
    assert front_chars(TheoryCardContent(**data)) == 32 + 140 + 100 + 28
    data["examples"][1]["translation"] = "d" * 9
    assert front_chars(TheoryCardContent(**data)) == 301
    assert any("300" in p for p in problems_of(data))


def test_is_printable():
    base = {"id": "q", "kind": "theory", "explain": ""}
    ok = {**base, "type": "mcq", "prompt": "p" * 70, "choices": [{"id": "a", "text": "c" * 24}], "correct_id": "a"}
    assert is_printable(ok)
    assert not is_printable({**ok, "prompt": "p" * 71})
    assert not is_printable({**ok, "choices": [{"id": "a", "text": "c" * 25}]})
    close = {**base, "type": "close", "prompt": "Fill", "sentence": "s" * 46, "correct": "x"}
    assert not is_printable(close)
    assert is_printable({**close, "sentence": "s" * 45})
    assert not is_printable({**base, "type": "match", "prompt": "m", "pairs": []})
    assert not is_printable({**base, "type": "order", "prompt": "o", "tokens": []})


def make_q(sort, kind, type_, printable=True, retired=False):
    return TheoryQuestion(
        theory_card_id=1, slug=f"q{sort}", type=type_, kind=kind, prompt="p", payload={},
        printable=printable, sort_order=sort, llm_model="m",
        retired_at=datetime.utcnow() if retired else None,
    )


def test_print_questions_theory_then_practice():
    qs = [
        make_q(0, "practice", "mcq"),
        make_q(1, "theory", "mcq", retired=True),
        make_q(2, "theory", "mcq"),
        make_q(3, "practice", "close"),
        make_q(4, "theory", "close", printable=False),
        make_q(5, "theory", "close"),
    ]
    got = print_questions(qs)
    assert [q.sort_order for q in got] == [2, 3]
    assert print_questions(qs[:1]) == [qs[0]]
    assert print_questions([make_q(1, "theory", "mcq", printable=False)]) == []
    only_theory = [make_q(1, "theory", "mcq"), make_q(2, "theory", "close"), make_q(3, "theory", "mcq")]
    assert [q.sort_order for q in print_questions(only_theory)] == [1, 2]


def test_naming():
    assert card_topic("morphology.article.definite") == "morphology.article"
    assert card_category("morphology.article.definite") == "morphology"


def test_front_too_long_is_reported_with_the_other_problems():
    data = examples_card(
        title="t" * 32,
        rule="r" * 140,
        examples=[{"text": "a" * 45, "translation": "b" * 55}, {"text": "c" * 20, "translation": "d" * 9}],
        visual="v" * 201,
    )
    problems = problems_of(data)
    assert any("300" in p for p in problems) and any("200" in p for p in problems)
