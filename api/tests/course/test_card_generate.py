"""The card prompt, its checks, storage and generation (the LLM is faked)."""
import copy
import json
from datetime import datetime

import pytest
from factories import ensure_lang, make_user
from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import Exercise, Lesson, TheoryCard, TheoryQuestion, UserTheoryCard
from app.services.course_service import card_generate as gen
from app.services.course_service.card_prompt import (
    SAMPLE_CARD,
    CardNeighbours,
    build_theory_batch_prompt,
    build_theory_card_prompt,
    card_neighbours,
    reply_shape,
    split_batch_reply,
)
from app.services.course_service.card_validate import validate_card_payload
from app.services.course_service.content import CardContentError
from app.services.llm_service import CARD_REASONING

NOW = datetime(2026, 12, 16, 10, 0, 0)


def _make(session: Session, name="morphology.article.definite_lo", step=1, learning="it", **kw) -> TheoryCard:
    ensure_lang(session, "en", "English")
    ensure_lang(session, learning, "Italian")
    card = TheoryCard(
        native_language_code="en", learning_language_code=learning, generation=1, step=step,
        name=name, cefr="A1", scope="lo before s + consonant", example="lo zaino",
        catalog_llm_model="m", **kw,
    )
    session.add(card)
    session.commit()
    session.refresh(card)
    return card


def _mcq(i: int) -> dict:
    return {
        "id": f"q{i}", "type": "mcq", "kind": "theory", "prompt": f"Which {i}?", "explain": "Because.",
        "choices": [{"id": c, "text": c} for c in "abcd"], "correct_id": "a",
    }


def _payload(n: int = 5, **front) -> dict:
    data = copy.deepcopy(SAMPLE_CARD)
    data["questions"] = [_mcq(i) for i in range(n)]
    data.update(front)
    return data


def _fake(answers: list, prompts: list):
    def call(prompt, **kwargs):
        prompts.append(prompt)
        return answers.pop(0), {"input_tokens": 10, "output_tokens": 5, "model_name": "fake"}
    return call


def test_prompt_carries_scope_neighbours_words_and_limits():
    with Session(engine) as session:
        card = _make(session)
        before = _make(session, "morphology.article.definite_il", step=0)
        after = _make(session, "morphology.article.indefinite_un", step=2)
        prompt = build_theory_card_prompt(
            card=card, neighbours=CardNeighbours([before], [after]), words=["libro", "zaino"],
            native_name="English", learning_name="Italian",
        )
    for text in ("lo before s + consonant", "lo zaino", "morphology.article.definite_il",
                 "morphology.article.indefinite_un", "libro, zaino", "260", "480", "18", "12", "visual", '"key"'):
        assert text in prompt
    assert "{native_name}" not in prompt and "{words}" not in prompt and "{sample}" not in prompt
    assert "{before}" not in prompt and "{after}" not in prompt and "{scope}" not in prompt
    assert "chapter" not in prompt


def test_prompt_without_neighbours_or_words_says_none():
    with Session(engine) as session:
        card = _make(session)
        prompt = build_theory_card_prompt(
            card=card, neighbours=CardNeighbours([], []), words=[], native_name="English", learning_name="Italian"
        )
    assert "on this topic (the learner knows them; do not repeat them): none" in prompt
    assert "and below): none" in prompt


def test_neighbours_same_topic_plus_adjacent_steps():
    with Session(engine) as session:
        card = _make(session, "a.b.c", step=5)
        _make(session, "a.b.x", step=3)
        _make(session, "z.z.z", step=4)
        _make(session, "a.b.y", step=6)
        _make(session, "q.q.q", step=7)
        got = card_neighbours(session, card)
        assert [c.name for c in got.before] == ["a.b.x", "z.z.z"]
        assert [c.name for c in got.after] == ["a.b.y"]


def test_prompt_sample_is_a_valid_card():
    prompt = build_theory_card_prompt(
        card=TheoryCard(name="n", cefr="A1", step=1, scope="s", example="e"),
        neighbours=CardNeighbours([], []), words=[], native_name="English", learning_name="Italian",
    )
    start = prompt.index("{\n \"title\"")
    sample, _ = json.JSONDecoder().raw_decode(prompt[start:])
    valid = validate_card_payload(sample)
    assert len(valid.questions) == 3


def test_validate_good_payload():
    valid = validate_card_payload(_payload(5))
    assert len(valid.questions) == 5
    assert all(q["printable"] is True for q in valid.questions)


def test_validate_drops_broken_questions_and_requires_three():
    broken = _mcq(1)
    del broken["correct_id"]
    data = _payload(0)
    data["questions"] = [_mcq(0), broken, _mcq(2), _mcq(2)]
    with pytest.raises(CardContentError) as exc:
        validate_card_payload(data)
    assert any("at least 3" in p for p in exc.value.problems)


def test_validate_reports_front_and_question_problems_together():
    data = _payload(1, rule="x" * 300)
    with pytest.raises(CardContentError) as exc:
        validate_card_payload(data)
    assert len(exc.value.problems) == 2


def test_validate_caps_questions_at_12():
    assert len(validate_card_payload(_payload(15)).questions) == 12


def test_generate_retries_once_with_problems(monkeypatch):
    prompts: list = []
    answers = [_payload(5, rule="x" * 300), _payload(5)]
    monkeypatch.setattr(gen, "call_llm_json", _fake(answers, prompts))
    monkeypatch.setattr(gen, "current_model", lambda kind: "model-x")
    with Session(engine) as session:
        card = _make(session)
        usage = gen.generate_card(session, card)
        session.commit()
        session.refresh(card)
        assert card.content["title"] == SAMPLE_CARD["title"]
        assert card.card_llm_model == "model-x"
        assert card.card_time_inserted is not None
        assert len(session.exec(select(TheoryQuestion).where(TheoryQuestion.theory_card_id == card.id)).all()) == 5
    assert len(prompts) == 2
    assert "Your card was rejected" in prompts[1] and "rule is 300 characters" in prompts[1]
    assert prompts[1].startswith(prompts[0])
    assert usage["input_tokens"] == 20 and usage["output_tokens"] == 10


def test_generate_fails_after_two_bad_answers(monkeypatch):
    prompts: list = []
    monkeypatch.setattr(gen, "call_llm_json", _fake([_payload(5, rule="x" * 300)] * 2, prompts))
    monkeypatch.setattr(gen, "current_model", lambda kind: "model-x")
    with Session(engine) as session:
        card = _make(session)
        with pytest.raises(gen.CardGenerationError) as exc:
            gen.generate_card(session, card)
        assert exc.value.problems
        session.commit()
        session.refresh(card)
        assert card.content is None
        assert session.exec(select(TheoryQuestion).where(TheoryQuestion.theory_card_id == card.id)).all() == []


def test_regenerate_retires_old_questions(monkeypatch):
    first, second = _payload(4), _payload(3)
    for q in second["questions"]:
        q["id"] = f"new-{q['id']}"
    monkeypatch.setattr(gen, "call_llm_json", _fake([first, second], []))
    monkeypatch.setattr(gen, "current_model", lambda kind: "model-x")
    with Session(engine) as session:
        card = _make(session)
        user = make_user(session, prefix="cg")
        gen.generate_card(session, card)
        session.commit()
        old = session.exec(select(TheoryQuestion).where(TheoryQuestion.theory_card_id == card.id)).all()
        deck = UserTheoryCard(user_id=user.id, theory_card_id=card.id, leitner_bin=1, next_review_at=NOW)
        lesson = Lesson(user_id=user.id, learning_language="it", kind="new", start_time=NOW, end_time=NOW)
        session.add(deck)
        session.add(lesson)
        session.commit()
        exercise = Exercise(
            lesson_id=lesson.id, user_theory_card_id=deck.id, theory_question_id=old[0].id,
            exercise_type="theory_mcq", result="success", start_time=NOW, end_time=NOW,
        )
        session.add(exercise)
        session.commit()
        gen.generate_card(session, card)
        session.commit()
        rows = session.exec(select(TheoryQuestion).where(TheoryQuestion.theory_card_id == card.id)).all()
        retired = [r for r in rows if r.retired_at is not None]
        active = [r for r in rows if r.retired_at is None]
        assert len(retired) == 4 and len(active) == 3
        assert {r.id for r in retired} == {r.id for r in old}
        assert all(r.slug.startswith("new-") for r in active)
        session.refresh(exercise)
        assert session.get(TheoryQuestion, exercise.theory_question_id).retired_at is not None


def test_new_visual_drops_the_image(monkeypatch):
    other = _payload(3, visual="A different scene.")
    same = _payload(3)
    monkeypatch.setattr(gen, "call_llm_json", _fake([same, other], []))
    monkeypatch.setattr(gen, "current_model", lambda kind: "model-x")
    with Session(engine) as session:
        card = _make(session, image_path="/assets/theory/1/m.webp", image_mtime=5, image_model="m")
        gen.generate_card(session, card)  # first content: visual was unset, so the image goes
        card.image_path, card.image_mtime, card.image_model = "/assets/theory/1/m.webp", 5, "m"
        session.commit()
        gen.generate_card(session, card)
        session.commit()
        session.refresh(card)
        assert card.content["visual"] == "A different scene."
        assert card.image_path is None and card.image_mtime is None and card.image_model is None


def test_same_visual_keeps_the_image(monkeypatch):
    monkeypatch.setattr(gen, "call_llm_json", _fake([_payload(3), _payload(3)], []))
    monkeypatch.setattr(gen, "current_model", lambda kind: "model-x")
    with Session(engine) as session:
        card = _make(session)
        gen.generate_card(session, card)
        card.image_path, card.image_mtime, card.image_model = "/assets/theory/1/m.webp", 5, "m"
        session.commit()
        gen.generate_card(session, card)
        session.commit()
        session.refresh(card)
        assert (card.image_path, card.image_mtime, card.image_model) == ("/assets/theory/1/m.webp", 5, "m")


def test_validate_needs_a_theory_question():
    data = _payload(5)
    for q in data["questions"]:
        q["kind"] = "practice"
    with pytest.raises(CardContentError) as exc:
        validate_card_payload(data)
    assert exc.value.problems == ['no valid question of kind "theory": at least one theory question is needed']
    data["questions"][2]["kind"] = "theory"
    assert len(validate_card_payload(data).questions) == 5


def _batch_fake(replies: list, calls: list):
    def call(prompt, **kwargs):
        calls.append((prompt, kwargs))
        reply = replies.pop(0)
        if isinstance(reply, Exception):
            raise reply
        return reply, {"input_tokens": 100, "output_tokens": 50, "total_tokens": 150, "model_name": "fake"}
    return call


def _three_cards(session: Session) -> list[TheoryCard]:
    return [
        _make(session, f"morphology.article.b{step}", step=step) for step in (3, 1, 2)
    ]


def test_batch_prompt_has_the_shared_part_once_and_every_entry():
    with Session(engine) as session:
        cards = _three_cards(session)
        prompt = build_theory_batch_prompt(
            cards=[(c, card_neighbours(session, c)) for c in cards], words=["libro", "zaino"],
            native_name="English", learning_name="Italian",
        )
    assert prompt.count("FRONT\n") == 1 and prompt.count('"title": "il, lo') == 1
    assert prompt.count("WORDS YOU KNOW (A1 and below): libro, zaino") == 1
    assert "You write 3 cards now" in prompt and 'keyed by each card\'s step' in prompt
    for step in (1, 2, 3):
        assert f"Step {step}: morphology.article.b{step}\n" in prompt
    assert prompt.count("What it teaches: lo before s + consonant") == 3
    assert "{" + "entries}" not in prompt and "{" + "count}" not in prompt


def test_split_batch_reply():
    assert split_batch_reply({"1": {"a": 1}, " 2": {"b": 2}, "x": {}}) == {1: {"a": 1}, 2: {"b": 2}}
    assert split_batch_reply({"cards": {"4": {"c": 3}}}) == {4: {"c": 3}}
    assert split_batch_reply(["no"]) == {}


def test_split_batch_reply_takes_a_list_whose_cards_carry_their_step():
    listed = [{"step": 2, "a": 1}, {"step": "3", "b": 2}, {"c": 3}, "x"]
    assert split_batch_reply({"cards": listed}) == {2: {"a": 1}, 3: {"b": 2}}
    assert split_batch_reply(listed) == {2: {"a": 1}, 3: {"b": 2}}
    assert listed[0] == {"step": 2, "a": 1}  # the reply itself is left as it was


def test_batch_of_three_is_one_call_and_three_cards(monkeypatch):
    calls: list = []
    reply = {str(step): _payload(4) for step in (1, 2, 3)}
    monkeypatch.setattr(gen, "call_llm_json", _batch_fake([reply], calls))
    monkeypatch.setattr(gen, "current_model", lambda kind: "model-x")
    with Session(engine) as session:
        cards = _three_cards(session)
        result = gen.generate_batch(session, cards)
        session.commit()
        assert sorted(result.made) == sorted(c.id for c in cards) and result.retry == {}
        for card in cards:
            session.refresh(card)
            assert card.content["key"] == SAMPLE_CARD["key"] and card.card_llm_model == "model-x"
            assert len(session.exec(select(TheoryQuestion).where(TheoryQuestion.theory_card_id == card.id)).all()) == 4
    assert len(calls) == 1
    assert calls[0][1]["timeout_s"] == gen.BATCH_TIMEOUT_S and calls[0][1]["max_output_tokens"] > 3 * 3000
    assert calls[0][1]["once"] is True  # no resend underneath: a failed batch falls back, never costs twice
    assert calls[0][1]["reasoning"] == CARD_REASONING == "low"
    assert result.usage["total_tokens"] == 150


def test_batch_returns_the_broken_and_missing_cards_with_their_problems(monkeypatch):
    calls: list = []
    reply = {"1": _payload(4), "2": _payload(4, rule="x" * 300), "7": _payload(4)}
    monkeypatch.setattr(gen, "call_llm_json", _batch_fake([reply], calls))
    monkeypatch.setattr(gen, "current_model", lambda kind: "model-x")
    with Session(engine) as session:
        three, one, two = _three_cards(session)
        result = gen.generate_batch(session, [three, one, two])
        session.commit()
        assert result.made == [one.id]
        assert any("rule is 300" in p for p in result.retry[two.id])
        assert result.retry[three.id] == []  # left out: never tried, so made alone from scratch
        session.refresh(two)
        assert two.content is None


def test_batch_call_that_fails_raises_and_stores_nothing(monkeypatch):
    monkeypatch.setattr(gen, "call_llm_json", _batch_fake([TimeoutError("slow")], []))
    with Session(engine) as session:
        cards = _three_cards(session)
        with pytest.raises(TimeoutError):
            gen.generate_batch(session, cards)
        assert all(c.content is None for c in cards)


def test_batch_must_be_one_level_and_at_most_25():
    with Session(engine) as session:
        a = _make(session, "a.b.c", step=1)
        b = _make(session, "a.b.d", step=2)
        b.cefr = "A2"
        with pytest.raises(ValueError):
            gen.generate_batch(session, [a, b])
        with pytest.raises(ValueError):
            gen.generate_batch(session, [a] * 26)


def test_single_retry_with_problems_is_one_call_told_them(monkeypatch):
    prompts: list = []
    monkeypatch.setattr(gen, "call_llm_json", _fake([_payload(5, rule="x" * 300)], prompts))
    monkeypatch.setattr(gen, "current_model", lambda kind: "model-x")
    with Session(engine) as session:
        card = _make(session)
        with pytest.raises(gen.CardGenerationError):
            gen.generate_card(session, card, ["rule is 300 characters (at most 260)"])
    assert len(prompts) == 1 and "Your card was rejected:\n- rule is 300 characters" in prompts[0]


def test_batch_list_reply_with_steps_is_used(monkeypatch):
    calls: list = []
    reply = {"cards": [dict(_payload(4), step=step) for step in (2, 1, 3)]}
    monkeypatch.setattr(gen, "call_llm_json", _batch_fake([reply], calls))
    monkeypatch.setattr(gen, "current_model", lambda kind: "model-x")
    with Session(engine) as session:
        cards = _three_cards(session)
        result = gen.generate_batch(session, cards)
        assert sorted(result.made) == sorted(c.id for c in cards) and result.retry == {}
    assert len(calls) == 1


def test_single_card_call_asks_for_low_reasoning(monkeypatch):
    seen: list = []

    def call(prompt, **kwargs):
        seen.append(kwargs)
        return _payload(4), {}

    monkeypatch.setattr(gen, "call_llm_json", call)
    monkeypatch.setattr(gen, "current_model", lambda kind: "model-x")
    with Session(engine) as session:
        gen.generate_card(session, _make(session))
    assert seen[0]["reasoning"] == CARD_REASONING


def test_prompt_asks_for_fuller_rules_real_tables_and_plain_titles():
    prompt = build_theory_card_prompt(
        card=TheoryCard(name="n", cefr="A1", step=1, scope="s", example="e"),
        neighbours=CardNeighbours([], []), words=[], native_name="English", learning_name="Lithuanian",
    )
    for text in ("2 or 3 full sentences", "or two short ones, is too little", "aim for 160 to 240",
                 "Most cards have one", "never capital against lower case", "no backticks in the title",
                 "the rule and, on most cards, a table", "3 when the rule allows"):
        assert text in prompt
    assert "s + consonant.\" is right" not in prompt  # no one-sentence rule held up as right


def test_split_batch_reply_reads_step_words_in_keys():
    assert split_batch_reply({"step 1": {"a": 1}, "Step_2": {"b": 2}}) == {1: {"a": 1}, 2: {"b": 2}}


def test_reply_shape_names_the_top_level_only():
    assert reply_shape({"cards": [1, 2, 3]}) == "object of 1 keys: cards (list of 3)"
    assert reply_shape({str(i): {} for i in range(9)}) == "object of 9 keys: 0, 1, 2, 3, 4, ..."
    assert reply_shape([{"title": "t", "rule": "r"}]) == "list of 1, first: object with title, rule"
    assert reply_shape("text") == "str"
    assert reply_shape({"x" * 80: 1, "cards": {"1": {}, "2": {}}}) == f"object of 2 keys: {'x' * 30}..., cards (object of 2 keys)"


def test_batch_with_nothing_usable_reports_the_reply_shape(monkeypatch):
    monkeypatch.setattr(gen, "call_llm_json", _batch_fake([{"cards": [_payload(4)] * 3}], []))
    monkeypatch.setattr(gen, "current_model", lambda kind: "model-x")
    with Session(engine) as session:
        result = gen.generate_batch(session, _three_cards(session))
    assert result.made == [] and len(result.retry) == 3
    assert result.reply_shape == "object of 1 keys: cards (list of 3)"


def test_split_batch_reply_reads_cards_keyed_by_their_name():
    """Seen on staging: 25 cards keyed by bit name instead of step."""
    names = {"introduction.language.family": 1, "phonology.consonants.caron_c": 5}
    reply = {"introduction.language.family": {"a": 1}, "phonology.consonants.caron_c": {"b": 2}, "x": {}}
    assert split_batch_reply(reply, names) == {1: {"a": 1}, 5: {"b": 2}}
    assert split_batch_reply({"cards": reply}, names) == {1: {"a": 1}, 5: {"b": 2}}
    listed = [{"name": "phonology.consonants.caron_c", "b": 2}]
    assert split_batch_reply(listed, names) == {5: {"b": 2}}


def test_a_table_cell_counts_without_its_backticks():
    """Seen on staging: a cell of 15 letters in backticks was rejected as 17."""

    def payload(cell):
        return {
            "title": "Age", "key": "metų", "rule": "Say your age with the genitive plural `metų`. "
            "Put the number first. Use it after `man`, `tau` or a name.",
            "table": {"header": ["Age", "Lithuanian"], "rows": [["30", cell], ["2", "`dveji metai`"]]},
            "examples": [{"text": "Man trisdešimt metų.", "translation": "I am thirty."},
                         {"text": "Jonui dveji metai.", "translation": "Jonas is two."}],
            "audio": False, "words": [], "visual": "A birthday cake.",
        }

    try:
        validate_card_payload(payload("`trisdešimt metų`"))
    except CardContentError as exc:
        assert not any("table cell" in p for p in exc.problems), exc.problems
    try:
        validate_card_payload(payload("`trisdešimt devyneri`"))  # 19 shown
        raise AssertionError("a 19-character cell passed")
    except CardContentError as exc:
        assert any("is 19 characters" in p for p in exc.problems), exc.problems
