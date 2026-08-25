"""Gemini prompt for a grammar-article quiz question bank."""
from __future__ import annotations

from typing import Literal

QuestionKinds = Literal["both", "theory", "practice"]

_STANDALONE = """\
Every question must be a standalone grammar item. The bank is reused later in spaced repetition with no article on screen. Test the rule the chapter taught; write the claim into the prompt itself (form, meaning, contrast, or word order). Never treat this reading as the subject of the question.
- Prompts and explain in language N.
- Examples, tokens, and T forms in language T.
- Forbidden in prompt, choices, and explain: referring to this reading ("this article", "the text", "this chapter", "this section", "this lesson", "as you just read", "according to the article", "what does the article say"). "Article" is fine when it means a grammatical article (il, the, un).
- Bad: "What does the article say about the feminine singular?"
- Good: "Which Italian article is feminine singular?"
"""

_TYPES = """\
Question types (pick the type that fits the claim):
- "mcq": four choices, one correct_id. Use for contrasts, correct sentence, error spotting.
- "match": 3–4 pairs {left, right}. left = T form, right = N gloss/use. Use for form↔use tables.
- "order": 3–6 tokens and correct (a permutation of tokens). Use only for sequence/word order.
Mix types across a heavy chapter.
"""

_SIZING = """\
Judge testability from the ACTUAL TEXT, not from CEFR alone:
- Vague overviews, "coming next", cultural intros, or untestable waffle → weight "none" and questions [].
- A thin chapter that states one small fact → 0–3 questions for that chapter.
- A medium chapter with a few rules → 4–8 questions for that chapter.
- A dense chapter (paradigms, contrasts, tables, many forms) → 10–15 questions for that chapter.
Never pad. Never write 12 paraphrases of one rule. Cover distinct claims.
Cap 15 questions per chapter and 40 for the whole article.
"""

_THEORY = """\
Theory questions (kind "theory"): test whether the learner recalls the rule itself — terminology, paradigms, form↔use, when to pick X vs Y. Do not require producing a new sentence.
"""

_PRACTICE = """\
Practice questions (kind "practice"): test whether the learner can apply the rule in a new example — correct sentence, error spotting, word order, filling a realistic phrase.

Practice items test the CONCEPT the chapter taught, not the article's own examples:
- Prompt, choices, tokens, and sentences must use NEW lexical items / situations.
- Same grammar claim as the chapter.
- Forbidden: copying, translating, or lightly paraphrasing an example sentence, table row, or mini-dialogue from the article.
- Good: a new sentence that still requires the same article/agreement/word-order rule.
- Bad: the chapter's "la casa grande" reused as an order item, or an MCQ whose correct choice is the article's sample sentence.
"""

_BOTH_MIX = """\
For each chapter: if rules or terminology were taught, write theory questions covering those claims. If forms or examples allow application, write practice questions too. Skip a kind the chapter cannot support. Never pad.
"""

_THEORY_ONLY = """\
Every question's kind must be "theory". Do not write practice questions.
"""

_PRACTICE_ONLY = """\
Every question's kind must be "practice". Do not write theory questions.
These are extra drills, not a recap of the reading. Invent fresh examples every time. Do not reuse sentences, tables, or dialogues from the article.
"""


def build_quiz_prompt(
    *,
    t_name: str,
    n_name: str,
    feature_name: str,
    feature_description: str,
    cefr: str,
    article_title: str,
    labeled_body: str,
    chapter_count: int,
    question_kinds: QuestionKinds = "both",
) -> str:
    """Build the Gemini user prompt for one article quiz.

    ``question_kinds`` selects which instruction blocks to include so a later
    on-demand generator can ask for practice-only items without paying for
    unused theory rules.
    """
    kinds: QuestionKinds
    if question_kinds in ("both", "theory", "practice"):
        kinds = question_kinds
    else:
        kinds = "both"
    last_chapter = chapter_count or 0
    header = f"""Language T (full name): {t_name}
Language N (full name): {n_name}
Feature name: {feature_name}
Feature description: {feature_description}
CEFR (hint only): {cefr}
Article title: {article_title}

The article is already split into chapters. Chapter 0 is the intro/preamble (may be empty).
Chapters 1–{last_chapter} are the body sections. Use these chapter numbers in every question.

Labeled article:
{labeled_body}

Instruction:
{_task_line(kinds)}
"""
    blocks = [header.strip(), _SIZING.strip()]
    if kinds in ("both", "theory"):
        blocks.append(_THEORY.strip())
    if kinds in ("both", "practice"):
        blocks.append(_PRACTICE.strip())
    if kinds == "both":
        blocks.append(_BOTH_MIX.strip())
    elif kinds == "theory":
        blocks.append(_THEORY_ONLY.strip())
    else:
        blocks.append(_PRACTICE_ONLY.strip())
    blocks.append(_TYPES.strip())
    blocks.append(_STANDALONE.strip())
    blocks.append(_json_shape(kinds))
    blocks.append("Return ONLY valid JSON (no markdown, no code fences, no extra text).")
    return "\n\n".join(blocks)


def _task_line(kinds: QuestionKinds) -> str:
    if kinds == "theory":
        return (
            "Write a theory-only quiz question bank for this article, "
            "for native speakers of language N who are learning language T."
        )
    if kinds == "practice":
        return (
            "Write a practice-only quiz question bank for this article, "
            "for native speakers of language N who are learning language T."
        )
    return (
        "Write a quiz question bank for this article, "
        "for native speakers of language N who are learning language T."
    )


def _json_shape(kinds: QuestionKinds) -> str:
    if kinds == "practice":
        kind_field = '"kind": "practice"'
        mcq_kind = '"kind": "practice"'
        match_kind = '"kind": "practice"'
        order_kind = '"kind": "practice"'
    elif kinds == "theory":
        kind_field = '"kind": "theory"'
        mcq_kind = '"kind": "theory"'
        match_kind = '"kind": "theory"'
        order_kind = '"kind": "theory"'
    else:
        kind_field = '"kind": "theory" | "practice"'
        mcq_kind = '"kind": "theory"'
        match_kind = '"kind": "theory"'
        order_kind = '"kind": "practice"'
    return f"""JSON shape:
{{
  "weight": "none" | "light" | "standard" | "heavy",
  "questions": [
    {{
      "id": "stable-slug",
      "chapter": 0,
      "type": "mcq",
      {mcq_kind},
      "prompt": "...",
      "explain": "one or two sentences, standalone",
      "choices": [{{"id": "a", "text": "..."}}, {{"id": "b", "text": "..."}}, {{"id": "c", "text": "..."}}, {{"id": "d", "text": "..."}}],
      "correct_id": "a"
    }},
    {{
      "id": "another-slug",
      "chapter": 1,
      "type": "match",
      {match_kind},
      "prompt": "...",
      "explain": "...",
      "pairs": [{{"left": "T form", "right": "N gloss"}}, {{"left": "...", "right": "..."}}, {{"left": "...", "right": "..."}}]
    }},
    {{
      "id": "order-slug",
      "chapter": 2,
      "type": "order",
      {order_kind},
      "prompt": "...",
      "explain": "...",
      "tokens": ["une", "voiture", "rouge"],
      "correct": ["une", "voiture", "rouge"]
    }}
  ]
}}
Each question includes {kind_field}."""
