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
    build_theory_card_prompt,
    card_neighbours,
)
from app.services.course_service.card_validate import validate_card_payload
from app.services.course_service.content import CardContentError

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
                 "morphology.article.indefinite_un", "libro, zaino", "140", "300", "12", "visual"):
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
    data = _payload(1, rule="x" * 200)
    with pytest.raises(CardContentError) as exc:
        validate_card_payload(data)
    assert len(exc.value.problems) == 2


def test_validate_caps_questions_at_12():
    assert len(validate_card_payload(_payload(15)).questions) == 12


def test_generate_retries_once_with_problems(monkeypatch):
    prompts: list = []
    answers = [_payload(5, rule="x" * 200), _payload(5)]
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
    assert "Your card was rejected" in prompts[1] and "rule is 200 characters" in prompts[1]
    assert prompts[1].startswith(prompts[0])
    assert usage["input_tokens"] == 20 and usage["output_tokens"] == 10


def test_generate_fails_after_two_bad_answers(monkeypatch):
    prompts: list = []
    monkeypatch.setattr(gen, "call_llm_json", _fake([_payload(5, rule="x" * 200)] * 2, prompts))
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
