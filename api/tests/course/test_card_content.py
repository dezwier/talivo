"""Theory card content: limits, parsing, printable questions."""
from datetime import datetime

import pytest

from app.models.models import TheoryQuestion
from app.schemas.course import TheoryCardContent
from app.services.course_service import limits
from app.services.course_service.content import (
    CardContentError,
    front_chars,
    parse_card_content,
    stored_content,
)
from app.services.course_service.naming import card_category, card_topic
from app.services.course_service.printable import is_printable, print_questions

EXAMPLES = [
    {"text": "Der Hund schläft.", "translation": "The dog sleeps."},
    {"text": "Die Katze spielt.", "translation": "The cat plays."},
]


def table_card(**over):
    data = {
        "title": "The definite article",
        "key": "der · die · das",
        "rule": "Use 'der', 'die' or 'das' by gender.",
        "table": {"header": ["Gender", "Article"], "rows": [["masc.", "der"], ["fem.", "die"]]},
        "examples": list(EXAMPLES),
        "visual": "A friendly door with three signs.",
    }
    data.update(over)
    return data


def examples_card(**over):
    data = {
        "title": "Greetings",
        "key": "hallo",
        "rule": "Say hallo to greet.",
        "examples": [{"text": "Hallo!", "translation": "Hello!"}, {"text": "Hallo, Anna!", "translation": "Hi, Anna!"}],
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
        key="k" * 19,
        rule="r" * 261,
        table={"header": ["a", "b"], "rows": [["x" * 17, "y"], ["a", "b"], ["a", "b"], ["a", "b"], ["a", "b"]]},
    )
    del data["visual"]
    text = " | ".join(problems_of(data))
    for part in ("title", "key is 19", "rule is 261", "5 rows", "cell", "visual"):
        assert part in text


def test_table_and_examples_together_and_table_optional():
    assert parse_card_content(table_card()).table is not None
    assert parse_card_content(table_card()).examples
    assert parse_card_content(table_card(table=None)).table is None


def test_key_is_required_short_and_bare():
    assert parse_card_content(table_card(key="č = ch")).key == "č = ch"
    assert parse_card_content(table_card(key="esu · esi · yra")).key == "esu · esi · yra"
    no_key = table_card()
    del no_key["key"]
    assert "key is missing" in problems_of(no_key)
    assert any("key is 19 characters (at most 18)" in p for p in problems_of(table_card(key="k" * 19)))
    assert any("backticks" in p for p in problems_of(table_card(key="`esu`")))


def test_new_limits():
    assert limits.TITLE_MAX == 32 and limits.KEY_MAX == 18 and limits.RULE_MAX == 260
    assert limits.TABLE_COLUMNS == (2, 3) and limits.TABLE_ROWS_MAX == 4 and limits.TABLE_CELL_MAX == 16
    assert limits.EXAMPLES == (2, 3) and limits.EXAMPLE_TEXT_MAX == 60 and limits.EXAMPLE_TRANSLATION_MAX == 70
    assert limits.FRONT_CHARS_MAX == 480 and limits.VISUAL_MAX == 200
    four_rows = {"header": ["a", "b", "c"], "rows": [["x" * 16, "y", "z"]] * 4}
    assert parse_card_content(table_card(rule="r" * 260, table=four_rows))


def test_examples_count_and_length():
    assert any("0 examples" in p for p in problems_of(examples_card(examples=[])))
    one = [{"text": "a", "translation": "b"}]
    assert any("1 examples" in p for p in problems_of(examples_card(examples=one)))
    assert parse_card_content(examples_card(examples=one * 3))
    assert any("4 examples" in p for p in problems_of(examples_card(examples=one * 4)))
    long_text = [{"text": "a" * 61, "translation": "b"}, {"text": "a", "translation": "b" * 71}]
    text = " | ".join(problems_of(examples_card(examples=long_text)))
    assert "at most 60" in text and "at most 70" in text
    assert parse_card_content(examples_card(examples=[{"text": "a" * 60, "translation": "b" * 70}] * 2))
    assert any("200" in p for p in problems_of(examples_card(visual="v" * 201)))


def _long_front(rule_chars: int) -> dict:
    table = {"header": ["a" * 16] * 3, "rows": [["x" * 16] * 3] * 4}
    return table_card(title="t" * 32, key="k" * 18, rule="r" * rule_chars, table=table)


def test_front_too_long():
    data = _long_front(190)
    assert front_chars(TheoryCardContent(**data)) == 32 + 18 + 190 + 16 * 15 == 480
    assert parse_card_content(data)
    data = _long_front(191)
    assert any("front text is 481 characters (at most 480)" in p for p in problems_of(data))


def test_front_chars_leave_out_the_examples():
    content = TheoryCardContent(**table_card())
    cells = sum(len(c) for c in content.table.header) + sum(len(c) for r in content.table.rows for c in r)
    assert front_chars(content) == len(content.title) + len(content.key) + len(content.rule) + cells


def test_old_content_still_reads():
    old = {
        "title": "Greetings", "rule": "Say `hallo`.", "table": None,
        "examples": [{"text": "Hallo!", "translation": "Hello!"}], "audio": False, "words": [], "visual": "v",
    }
    content = stored_content(1, old)
    assert content is not None and content.key is None and len(content.examples) == 1
    assert stored_content(2, {"title": "t", "rule": "r", "table": {"header": ["a"], "rows": []}, "visual": "v"})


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
    data = _long_front(191)
    data["visual"] = "v" * 201
    problems = problems_of(data)
    assert any("480" in p for p in problems) and any("200" in p for p in problems)


def test_a_table_needs_two_rows_and_a_title_no_backticks():
    one_row = {"header": ["Capital", "Lower case"], "rows": [["Š", "š"]]}
    problems = problems_of(table_card(table=one_row))
    assert any("table has 1 rows (from 2 to 4" in p and "add a row that teaches something more" in p for p in problems)
    assert any("title has backticks" in p for p in problems_of(table_card(title="The sound of `š`")))
    assert parse_card_content(table_card(title="The sound of š"))
