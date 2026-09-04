"""Validator and grammar_article_quiz cron: write / skip / overwrite."""
from __future__ import annotations

from datetime import datetime
import uuid

import pytest
from sqlmodel import Session, select

from app.core.database import engine
from app.crons.jobs import grammar_article_quiz, grammar_articles
from app.models.grammar_catalog import DEFAULT_GRAMMAR_GENERATION_MODEL
from app.models.models import GrammarCatalog, Language, User
from app.models.grammar_question import GrammarQuestion
from app.services.grammar_catalog_service.pair import GrammarPair, rank_guide_queue
from app.models.user_grammar_question import UserGrammarQuestion
from app.services.grammar_catalog_service.quiz import (
    QuizValidationError,
    append_practice_questions_for_catalog,
    assemble_quiz_for_catalog,
    replace_quiz_for_catalog,
    validate_quiz_payload,
)
from app.services.user_grammar_service import record_question_answer
from app.services.grammar_catalog_service.quiz_prompt import build_quiz_prompt


def _mcq(*, qid: str = "it-def-art-c1-01", chapter: int = 1, kind: str | None = None) -> dict:
    item = {
        "id": qid,
        "chapter": chapter,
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


def _match(*, qid: str = "it-def-art-c1-02", chapter: int = 1) -> dict:
    return {
        "id": qid,
        "chapter": chapter,
        "type": "match",
        "prompt": "Match each article with its use.",
        "explain": "il/lo/la/i each mark a different number or gender.",
        "pairs": [
            {"left": "il", "right": "masculine singular"},
            {"left": "la", "right": "feminine singular"},
            {"left": "i", "right": "masculine plural"},
        ],
    }


def _order(*, qid: str = "it-def-art-c1-03", chapter: int = 1) -> dict:
    return {
        "id": qid,
        "chapter": chapter,
        "type": "order",
        "prompt": "Put the words in Italian order.",
        "explain": "The article comes before the noun.",
        "tokens": ["la", "casa", "grande"],
        "correct": ["la", "casa", "grande"],
    }


def _close(
    *,
    qid: str = "it-def-art-c1-04",
    chapter: int = 1,
    sentence: str = "___ casa è grande.",
    correct: object = "La",
    kind: str | None = None,
) -> dict:
    item = {
        "id": qid,
        "chapter": chapter,
        "type": "close",
        "prompt": "Complete with the correct Italian article.",
        "explain": "la marks feminine singular.",
        "sentence": sentence,
        "correct": correct,
    }
    if kind is not None:
        item["kind"] = kind
    return item


_PROMPT_KW = dict(
    t_name="Italian",
    n_name="English",
    feature_name="Definite articles",
    feature_description="il, lo, la, i, gli, le",
    cefr="A1",
    article_title="Italian definite articles",
    labeled_body="[chapter 1]\nla is feminine singular.",
    chapter_count=1,
)


def test_validate_quiz_payload_accepts_mcq_match_and_order():
    quiz = validate_quiz_payload(
        {"weight": "heavy", "questions": [_mcq(), _match(), _order()]},
        chapter_count=1,
    )
    assert quiz["version"] == 1
    assert quiz["weight"] == "heavy"
    assert [q["type"] for q in quiz["questions"]] == ["mcq", "match", "order"]
    assert [q["kind"] for q in quiz["questions"]] == ["theory", "theory", "practice"]


def test_validate_quiz_payload_shuffles_mcq_choice_order(monkeypatch):
    """Correct answer must not stay glued to the first slot after validation."""
    seq = iter([0, 0, 0])  # Fisher–Yates with zeros → rotate last item forward

    def fake_shuffle(items: list) -> None:
        # Mirror Dart List.shuffle with nextInt→0 for a stable assertion.
        for i in range(len(items) - 1, 0, -1):
            j = next(seq)
            items[i], items[j] = items[j], items[i]

    monkeypatch.setattr(
        "app.services.grammar_catalog_service.quiz.random.shuffle",
        fake_shuffle,
    )
    item = _mcq()
    item["correct_id"] = "a"
    item["choices"] = [
        {"id": "a", "text": "correct"},
        {"id": "b", "text": "wrong-1"},
        {"id": "c", "text": "wrong-2"},
        {"id": "d", "text": "wrong-3"},
    ]
    quiz = validate_quiz_payload(
        {"weight": "standard", "questions": [item]},
        chapter_count=1,
    )
    choice_ids = [c["id"] for c in quiz["questions"][0]["choices"]]
    assert choice_ids == ["b", "c", "d", "a"]
    assert quiz["questions"][0]["correct_id"] == "a"
    assert choice_ids[0] != quiz["questions"][0]["correct_id"]


def test_validate_quiz_payload_accepts_close():
    quiz = validate_quiz_payload(
        {"weight": "light", "questions": [_close()]},
        chapter_count=1,
    )
    question = quiz["questions"][0]
    assert question["type"] == "close"
    assert question["kind"] == "practice"
    assert question["sentence"] == "___ casa è grande."
    assert question["correct"] == "La"


def test_validate_quiz_payload_close_kind_is_always_practice():
    quiz = validate_quiz_payload(
        {"weight": "light", "questions": [_close(kind="theory")]},
        chapter_count=1,
    )
    assert quiz["questions"][0]["kind"] == "practice"


def test_validate_quiz_payload_drops_invalid_close():
    quiz = validate_quiz_payload(
        {
            "weight": "light",
            "questions": [
                _close(qid="ok"),
                _close(qid="no-blank", sentence="la casa è grande."),
                _close(qid="two-blanks", sentence="___ casa è ___ grande."),
                _close(qid="empty-answer", correct=""),
                _close(qid="list-answer", correct=["La"]),
                _mcq(qid="keep-mcq"),
            ],
        },
        chapter_count=1,
    )
    assert [q["id"] for q in quiz["questions"]] == ["keep-mcq", "ok"]


def test_validate_quiz_payload_accepts_bare_question_list():
    """Gemini drops the {weight, questions} wrapper often enough to tolerate it."""
    quiz = validate_quiz_payload([_mcq(), _match()], chapter_count=1)
    assert quiz["weight"] == "standard"
    assert [q["type"] for q in quiz["questions"]] == ["mcq", "match"]


def test_validate_quiz_payload_still_rejects_non_object_root():
    with pytest.raises(QuizValidationError):
        validate_quiz_payload("questions go here", chapter_count=1)


def test_validate_quiz_payload_none_weight_stores_empty_bank():
    quiz = validate_quiz_payload({"weight": "none", "questions": []}, chapter_count=2)
    assert quiz == {"version": 1, "weight": "none", "questions": []}


def test_validate_quiz_payload_rejects_non_none_weight_with_no_valid_questions():
    with pytest.raises(QuizValidationError):
        validate_quiz_payload({"weight": "standard", "questions": []}, chapter_count=1)


def test_quiz_prompt_requires_standalone_questions_not_article_references():
    prompt = grammar_article_quiz._build_prompt(
        t_name="Italian",
        n_name="English",
        feature_name="Definite articles",
        feature_description="il, lo, la, i, gli, le",
        cefr="A1",
        article_title="Italian definite articles",
        labeled_body="[chapter 1]\nla is feminine singular.",
        chapter_count=1,
    )
    assert "standalone grammar item" in prompt
    assert "what does the article say" in prompt
    assert "Which Italian article is feminine singular, `la` or `il`?" in prompt
    assert "single backticks" in prompt
    assert "no article on screen" in prompt


def test_quiz_prompt_both_includes_theory_and_practice_blocks():
    prompt = build_quiz_prompt(**_PROMPT_KW, question_kinds="both")
    assert "recalls the rule itself" in prompt
    assert "NEW lexical items" in prompt
    assert "if rules or terminology were taught" in prompt
    assert "extra drills" not in prompt
    assert '"kind": "theory" | "practice"' in prompt
    assert "single backticks" in prompt
    assert "`la`" in prompt


def test_quiz_prompt_practice_omits_theory_and_requires_fresh_examples():
    prompt = build_quiz_prompt(**_PROMPT_KW, question_kinds="practice")
    assert "recalls the rule itself" not in prompt
    assert "NEW lexical items" in prompt
    assert "extra drills, not a recap of the reading" in prompt
    assert "practice-only quiz question bank" in prompt
    assert '"kind": "theory" | "practice"' not in prompt
    assert '"kind": "practice"' in prompt
    assert '"type": "close"' in prompt
    assert "exactly one ___ blank" in prompt


def test_quiz_prompt_theory_omits_practice_block():
    prompt = build_quiz_prompt(**_PROMPT_KW, question_kinds="theory")
    assert "recalls the rule itself" in prompt
    assert "NEW lexical items" not in prompt
    assert "Do not write practice questions" in prompt
    assert '"type": "close"' not in prompt
    assert "exactly one ___ blank" not in prompt


def test_quiz_prompt_both_includes_close_type():
    prompt = build_quiz_prompt(**_PROMPT_KW, question_kinds="both")
    assert '"type": "close"' in prompt
    assert "exactly one ___ blank" in prompt
    assert "close sentence" in prompt


def test_quiz_prompt_omits_existing_and_target_count_by_default():
    prompt = build_quiz_prompt(**_PROMPT_KW, question_kinds="practice")
    assert "Existing items" not in prompt
    assert "Write exactly" not in prompt
    assert "Judge testability from the ACTUAL TEXT" in prompt


def test_quiz_prompt_includes_existing_questions_and_target_count():
    prompt = build_quiz_prompt(
        **_PROMPT_KW,
        question_kinds="practice",
        existing_questions=[
            {
                "slug": "old-1",
                "type": "mcq",
                "kind": "practice",
                "chapter": 1,
                "prompt": "Which form is feminine?",
            }
        ],
        target_count=10,
    )
    assert "Existing items" in prompt
    assert "old-1" in prompt
    assert "Which form is feminine?" in prompt
    assert "[practice mcq ch1] old-1" in prompt
    assert "Write exactly 10 new practice questions" in prompt
    assert "Write 10 new practice-only questions" in prompt
    assert "Judge testability from the ACTUAL TEXT" not in prompt


def test_validate_quiz_payload_sorts_theory_then_practice_then_chapter():
    quiz = validate_quiz_payload(
        {
            "weight": "heavy",
            "questions": [
                _order(qid="p-ch1", chapter=1),
                _mcq(qid="t-ch2", chapter=2, kind="theory"),
                _mcq(qid="p-ch0", chapter=0, kind="practice"),
                _mcq(qid="t-ch1", chapter=1, kind="theory"),
            ],
        },
        chapter_count=2,
    )
    assert [q["id"] for q in quiz["questions"]] == ["t-ch1", "t-ch2", "p-ch0", "p-ch1"]
    assert [q["kind"] for q in quiz["questions"]] == [
        "theory",
        "theory",
        "practice",
        "practice",
    ]


def test_validate_quiz_payload_kind_fallback_order_is_practice():
    quiz = validate_quiz_payload(
        {"weight": "light", "questions": [_mcq(), _order()]},
        chapter_count=1,
    )
    kinds = {q["id"]: q["kind"] for q in quiz["questions"]}
    assert kinds["it-def-art-c1-01"] == "theory"
    assert kinds["it-def-art-c1-03"] == "practice"


def test_validate_quiz_payload_drops_unknown_types_and_duplicate_ids():
    quiz = validate_quiz_payload(
        {
            "weight": "light",
            "questions": [
                _mcq(qid="keep-me"),
                {**_mcq(qid="keep-me"), "prompt": "duplicate id"},
                {
                    "id": "bad-type",
                    "chapter": 1,
                    "type": "cloze",
                    "prompt": "Fill in.",
                    "explain": "nope",
                },
            ],
        },
        chapter_count=1,
    )
    assert [q["id"] for q in quiz["questions"]] == ["keep-me"]


def test_validate_quiz_payload_drops_chapter_out_of_range():
    quiz = validate_quiz_payload(
        {
            "weight": "light",
            "questions": [_mcq(qid="ok", chapter=1), _mcq(qid="too-far", chapter=9)],
        },
        chapter_count=1,
    )
    assert [q["id"] for q in quiz["questions"]] == ["ok"]


def test_fetch_features_orders_by_combo_busyness(client):
    with Session(engine) as session:
        _ensure_lang(session, "qy", "Test QY")
        _ensure_lang(session, "qz", "Test QZ")
        _ensure_lang(session, "it", "Italian")
        session.add_all(
            [
                GrammarCatalog(
                    native_language_code="qy",
                    learning_language_code="it",
                    name="syntax.en.a1",
                    description="d",
                    example="e",
                    cefr="A1",
                    step=1,
                    text="## Forms\n\nIl.",
                ),
                GrammarCatalog(
                    native_language_code="qy",
                    learning_language_code="it",
                    name="syntax.en.a2",
                    description="d",
                    example="e",
                    cefr="A2",
                    step=1,
                    text="## Forms\n\nGli.",
                ),
                GrammarCatalog(
                    native_language_code="qz",
                    learning_language_code="it",
                    name="syntax.nl.a1",
                    description="d",
                    example="e",
                    cefr="A1",
                    step=4,
                    text="## Forms\n\nDe.",
                ),
                GrammarCatalog(
                    native_language_code="qz",
                    learning_language_code="it",
                    name="syntax.nl.a2",
                    description="d",
                    example="e",
                    cefr="A2",
                    step=1,
                    text="## Forms\n\nHet.",
                ),
            ]
        )
        session.flush()
        _add_pair_user(session, native="qz", learning="it")
        _add_pair_user(session, native="qz", learning="it")
        _add_pair_user(session, native="qy", learning="it")
        session.commit()
        features = grammar_article_quiz._fetch_features(
            session,
            pairs=[
                GrammarPair(native="qy", learning="it"),
                GrammarPair(native="qz", learning="it"),
            ],
            model=DEFAULT_GRAMMAR_GENERATION_MODEL,
        )
        ranked, busyness, skipped = rank_guide_queue(session, features)

    assert skipped == 2
    assert [f["name"] for f in ranked] == ["syntax.nl.a1", "syntax.en.a1"]
    candidates = [
        f for f in ranked if grammar_article_quiz._is_candidate(f, overwrite=False)
    ]
    assert grammar_article_quiz._queue_combo_lines(candidates, busyness) == [
        "qz-it A1: 2 users, 0 reads (1)",
        "qy-it A1: 1 user, 0 reads (1)",
    ]


def test_queue_stats_separates_no_article_from_already_present():
    features = [
        {"text": "## Forms\n\nIl.", "has_quiz": False},
        {"text": "## Forms\n\nLa.", "has_quiz": True},
        {"text": "", "has_quiz": False},
        {"text": "   ", "has_quiz": True},
    ]
    candidates, already_present, no_article = grammar_article_quiz._queue_stats(
        features, overwrite=False
    )
    assert len(candidates) == 1
    assert already_present == 1
    assert no_article == 2
    assert grammar_article_quiz._queue_extra(
        already_present=0, no_article=1853
    ) == " (no article=1853)"
    assert grammar_article_quiz._queue_extra(
        already_present=12, no_article=1853
    ) == " (already present=12, no article=1853)"


def _ensure_lang(session: Session, code: str, name: str) -> None:
    if session.get(Language, code) is None:
        session.add(Language(code=code, name=name))
        session.flush()


def _add_pair_user(session: Session, *, native: str, learning: str) -> User:
    suf = uuid.uuid4().hex[:8]
    user = User(
        username=f"quiz_u_{suf}",
        email=f"quiz_u_{suf}@test.local",
        password=User.hash_password("pw"),
        lang_native=native,
        lang_learning=learning,
    )
    session.add(user)
    session.flush()
    return user


def _seed_article_row(session: Session, *, quiz: dict | None = None) -> int:
    _ensure_lang(session, "it", "Italian")
    catalog = GrammarCatalog(
        native_language_code="en",
        learning_language_code="it",
        name="syntax.articles.quiz",
        description="Feature blurb",
        example="Ciao.",
        cefr="A1",
        step=1,
        model="test-model",
        title="Definite articles",
        article_description="How the article works.",
        text="## Forms\n\nLe and la agree with gender.",
    )
    session.add(catalog)
    _add_pair_user(session, native="en", learning="it")
    session.commit()
    if quiz is not None:
        replace_quiz_for_catalog(session, catalog, quiz)
        session.commit()
    return int(catalog.id)


def _question_slugs(session: Session, catalog_id: int) -> list[str]:
    rows = session.exec(
        select(GrammarQuestion)
        .where(GrammarQuestion.grammar_catalog_id == catalog_id)
        .order_by(GrammarQuestion.sort_order, GrammarQuestion.id)
    ).all()
    return [row.slug for row in rows]


def _valid_llm_quiz() -> dict:
    return {"weight": "standard", "questions": [_mcq()]}


def test_quiz_job_writes_quiz_skips_when_present_and_overwrite_replaces(
    client, monkeypatch, capsys
):
    client.get("/health")
    with Session(engine) as session:
        catalog_id = _seed_article_row(session)

    monkeypatch.setattr(
        grammar_article_quiz,
        "call_gemini_api",
        lambda **_kwargs: (
            _valid_llm_quiz(),
            {"total_tokens": 4, "cost_usd": 0.0},
        ),
    )
    monkeypatch.setattr(
        grammar_article_quiz,
        "get_gemini_grammar_article_temperature",
        lambda: 0.0,
    )

    with Session(engine) as session:
        grammar_article_quiz.run(
            session,
            overwrite=False,
            pairs=["en-it"],
            native=None,
            learning=None,
            model_name="test-model",
        )

    out = capsys.readouterr().out
    assert "Candidates: 1 missing quizzes; will generate 1" in out
    assert any(
        line.startswith("en-it A1:") and line.endswith("(1)")
        for line in out.splitlines()
    )
    assert "OK [1/1] en-it A1 step=1 syntax.articles.quiz" in out

    with Session(engine) as session:
        catalog = session.get(GrammarCatalog, catalog_id)
        assert catalog is not None
        assert catalog.quiz_weight == "standard"
        assert _question_slugs(session, catalog_id) == ["it-def-art-c1-01"]

    calls = {"n": 0}

    def _should_not_call(**_kwargs):
        calls["n"] += 1
        raise AssertionError("Gemini should not run when quiz is already present")

    monkeypatch.setattr(grammar_article_quiz, "call_gemini_api", _should_not_call)

    with Session(engine) as session:
        grammar_article_quiz.run(
            session,
            overwrite=False,
            pairs=["en-it"],
            native=None,
            learning=None,
            model_name="test-model",
        )
    skip_out = capsys.readouterr().out
    assert "Candidates: 0 missing quizzes" in skip_out
    assert calls["n"] == 0

    replacement = {
        "weight": "light",
        "questions": [_mcq(qid="replaced-01")],
    }
    monkeypatch.setattr(
        grammar_article_quiz,
        "call_gemini_api",
        lambda **_kwargs: (replacement, {"total_tokens": 2, "cost_usd": 0.0}),
    )

    with Session(engine) as session:
        grammar_article_quiz.run(
            session,
            overwrite=True,
            pairs=["en-it"],
            native=None,
            learning=None,
            model_name="test-model",
        )

    with Session(engine) as session:
        catalog = session.get(GrammarCatalog, catalog_id)
        assert catalog is not None
        assert catalog.quiz_weight == "light"
        assert _question_slugs(session, catalog_id) == ["replaced-01"]


def test_quiz_job_keeps_practice_questions_and_answers(client, monkeypatch, capsys):
    """A practice top-up fills the bank while quiz_weight is still null."""
    client.get("/health")
    with Session(engine) as session:
        catalog_id = _seed_article_row(session)
        user = _add_pair_user(session, native="en", learning="it")
        user_id = int(user.id)
        catalog = session.get(GrammarCatalog, catalog_id)
        assert catalog is not None
        append_practice_questions_for_catalog(
            session,
            catalog,
            {"weight": "standard", "questions": [_mcq(qid="practice-01")]},
        )
        session.commit()
        assert catalog.quiz_weight is None
        practice = session.exec(
            select(GrammarQuestion).where(
                GrammarQuestion.grammar_catalog_id == catalog_id
            )
        ).one()
        practice_id = int(practice.id)
        record_question_answer(
            session,
            user_id=user_id,
            grammar_question_id=practice_id,
            succeeded=True,
        )

    monkeypatch.setattr(
        grammar_article_quiz,
        "call_gemini_api",
        lambda **_kwargs: (
            {"weight": "standard", "questions": [_mcq(qid="theory-01")]},
            {"total_tokens": 4, "cost_usd": 0.0},
        ),
    )
    monkeypatch.setattr(
        grammar_article_quiz,
        "get_gemini_grammar_article_temperature",
        lambda: 0.0,
    )

    with Session(engine) as session:
        grammar_article_quiz.run(
            session,
            overwrite=False,
            pairs=["en-it"],
            native=None,
            learning=None,
            model_name="test-model",
        )

    with Session(engine) as session:
        catalog = session.get(GrammarCatalog, catalog_id)
        assert catalog is not None
        assert catalog.quiz_weight == "standard"
        assert _question_slugs(session, catalog_id) == ["practice-01", "theory-01"]
        answers = session.exec(
            select(UserGrammarQuestion).where(
                UserGrammarQuestion.user_id == user_id,
                UserGrammarQuestion.grammar_question_id == practice_id,
            )
        ).all()
        assert len(answers) == 1
        assert answers[0].succeeded is True


def test_grammar_articles_overwrite_clears_quiz(client, monkeypatch, capsys):
    client.get("/health")
    existing = {"version": 1, "weight": "standard", "questions": [_mcq()]}
    with Session(engine) as session:
        catalog_id = _seed_article_row(session, quiz=existing)

    monkeypatch.setattr(
        grammar_articles,
        "call_gemini_api",
        lambda **_kwargs: (
            {
                "description": "Short EN",
                "text": "New article body",
                "feature_title": "New title",
            },
            {"total_tokens": 3, "cost_usd": 0.0},
        ),
    )
    monkeypatch.setattr(
        grammar_articles,
        "get_gemini_grammar_article_temperature",
        lambda: 0.0,
    )

    with Session(engine) as session:
        grammar_articles.run(
            session,
            overwrite=True,
            pairs=["en-it"],
            native=None,
            learning=None,
            model_name="test-model",
        )

    with Session(engine) as session:
        catalog = session.get(GrammarCatalog, catalog_id)
        assert catalog is not None
        assert catalog.text == "New article body"
        assert catalog.quiz_weight is None
        assert _question_slugs(session, catalog_id) == []


def test_quiz_job_calls_catalog_generation_model(client, monkeypatch):
    client.get("/health")
    with Session(engine) as session:
        _ensure_lang(session, "en", "English")
        _ensure_lang(session, "it", "Italian")
        old = GrammarCatalog(
            native_language_code="en",
            learning_language_code="it",
            name="syntax.old",
            description="old",
            example="Ciao.",
            cefr="A1",
            step=1,
            model="old-model",
            time_inserted=datetime(2024, 1, 1),
            title="Old title",
            article_description="Old desc",
            text="## Forms\n\nIl.",
        )
        new = GrammarCatalog(
            native_language_code="en",
            learning_language_code="it",
            name="syntax.new",
            description="new",
            example="Ciao.",
            cefr="A1",
            step=1,
            model="gemini-3.1-pro-preview",
            time_inserted=datetime(2026, 1, 1),
            title="New title",
            article_description="New desc",
            text="## Forms\n\nLa.",
        )
        session.add(old)
        session.add(new)
        _add_pair_user(session, native="en", learning="it")
        session.commit()
        old_id = int(old.id)
        new_id = int(new.id)

    seen: dict[str, str] = {}

    def _fake(**kwargs):
        seen["model"] = kwargs["model_name"]
        return (
            _valid_llm_quiz(),
            {"total_tokens": 4, "cost_usd": 0.0},
        )

    monkeypatch.setattr(grammar_article_quiz, "call_gemini_api", _fake)
    monkeypatch.setattr(
        grammar_article_quiz,
        "get_gemini_grammar_article_temperature",
        lambda: 0.0,
    )

    with Session(engine) as session:
        grammar_article_quiz.run(
            session,
            overwrite=False,
            pairs=["en-it"],
            native=None,
            learning=None,
            model_name=None,
        )

    assert seen["model"] == "gemini-3.1-pro-preview"
    with Session(engine) as session:
        old_row = session.get(GrammarCatalog, old_id)
        new_row = session.get(GrammarCatalog, new_id)
        assert old_row is not None
        assert old_row.quiz_weight is None
        assert _question_slugs(session, old_id) == []
        assert new_row is not None
        assert new_row.quiz_weight == "standard"
        assert _question_slugs(session, new_id) == ["it-def-art-c1-01"]


def test_replace_quiz_stores_kind_and_assemble_exposes_it(client):
    client.get("/health")
    quiz = validate_quiz_payload(
        {
            "weight": "standard",
            "questions": [
                _mcq(qid="p1", chapter=1, kind="practice"),
                _mcq(qid="t1", chapter=1, kind="theory"),
            ],
        },
        chapter_count=1,
    )
    with Session(engine) as session:
        catalog_id = _seed_article_row(session, quiz=quiz)
        catalog = session.get(GrammarCatalog, catalog_id)
        assembled = assemble_quiz_for_catalog(session, catalog)
    assert assembled is not None
    assert [q["slug"] for q in assembled["questions"]] == ["t1", "p1"]
    assert [q["kind"] for q in assembled["questions"]] == ["theory", "practice"]
    assert all(q["grammar_catalog_id"] == catalog_id for q in assembled["questions"])

