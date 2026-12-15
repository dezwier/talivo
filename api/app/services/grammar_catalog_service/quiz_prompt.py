"""LLM prompt for a grammar-article quiz question bank."""
from __future__ import annotations

from typing import Any, Literal, Sequence

QuestionKinds = Literal["both", "theory", "practice"]

_STANDALONE = """\
Every question must be a standalone grammar item. The bank is reused later in spaced repetition with no article on screen. Test the rule the chapter taught; write the claim into the prompt itself (form, meaning, contrast, or word order). Never treat this reading as the subject of the question.
- Prompts and explain in language N.
- Examples, tokens, and T forms in language T.
- In prompt, explain, and mixed N+T choice text, wrap every language-T word, form, or short phrase in single backticks (example: `la`, `gli`). Never mark T with italics or quotation marks.
- match left, order tokens, close sentence, and T-only choices are already T: write them as plain T, no backticks.
- Forbidden in prompt, choices, and explain: referring to this reading ("this article", "the text", "this chapter", "this section", "this lesson", "as you just read", "according to the article", "what does the article say"). "Article" is fine when it means a grammatical article (il, the, un).
- Bad: "What does the article say about the feminine singular?"
- Good: "Which Italian article is feminine singular, `la` or `il`?"
"""

_TYPES = """\
Question types (pick the type that fits the claim):
- "mcq": four choices, one correct_id. Use for contrasts, correct sentence, error spotting.
- "match": 3–4 pairs {left, right}. left = T form, right = N gloss/use. Use for form↔use tables.
- "order": 3–6 tokens and correct (a permutation of tokens). Use only for sequence/word order.
Mix types across a heavy chapter.
"""

_TYPES_WITH_CLOSE = """\
Question types (pick the type that fits the claim):
- "mcq": four choices, one correct_id. Use for contrasts, correct sentence, error spotting.
- "match": 3–4 pairs {left, right}. left = T form, right = N gloss/use. Use for form↔use tables.
- "order": 3–6 tokens and correct (a permutation of tokens). Use only for sequence/word order.
- "close": one language-T sentence with exactly one ___ blank, and one correct string (the fill-in). Use for producing a form in a new example (articles, endings, prepositions). Never multiple blanks. Kind is always "practice".
Mix types across a heavy chapter.
"""

_FAIR = """\
Every question has exactly one right answer, and a learner who knows the rule gets it right:
- mcq: the wrong choices are mistakes a speaker of language N would plausibly make (a wrong ending, N word order, a false friend), never absurd ones; choices of similar length; no "all/none of the above".
- match: each left belongs to exactly one right.
- order: only one order is correct. Language T word order is often free: pick a sentence where the order is fixed by the rule tested, or use another type.
- close: only one word or form fits the blank; the prompt says what to fill in (form, case, tense) and gives the base word when the learner must inflect it.
- Use vocabulary the learner knows at the article's CEFR level; test only what the article teaches, and only forms you are sure are correct.
"""

_SIZING = """\
Judge testability from the ACTUAL TEXT, not from CEFR alone:
- Vague overviews, "coming next", cultural intros, or untestable waffle → weight "none" and questions [].
- A thin chapter that states one small fact → 0–3 questions for that chapter.
- A medium chapter with a few rules → 4–8 questions for that chapter.
- A dense chapter (paradigms, contrasts, tables, many forms) → 8–12 questions for that chapter.
Never pad. Never write 12 paraphrases of one rule. Cover distinct claims.
Cap 12 questions per chapter and 25 for the whole article.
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

_TARGET_COUNT_SIZING = """\
Write exactly {n} new practice questions. Spread them across chapters when the text supports it.
Never pad. Never paraphrase one rule into many items. Cap 12 questions per chapter.
"""

_EXISTING_HEADER = """\
Existing items (do not repeat or lightly paraphrase). Each new question needs a new "id" slug not in this list:
"""


def compact_existing_question_lines(items: Sequence[dict[str, Any]]) -> str:
    """One compact line per existing question (slug, type, kind, chapter, prompt)."""
    lines: list[str] = []
    for item in items:
        slug = str(item.get("slug") or item.get("id") or "").strip()
        prompt = str(item.get("prompt") or "").strip()
        if not slug and not prompt:
            continue
        qtype = str(item.get("type") or "").strip() or "?"
        kind = str(item.get("kind") or "").strip() or "?"
        chapter = item.get("chapter")
        try:
            chapter_s = str(int(chapter))
        except (TypeError, ValueError):
            chapter_s = "?"
        lines.append(f"- [{kind} {qtype} ch{chapter_s}] {slug} | {prompt}")
    return "\n".join(lines)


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
    existing_questions: Sequence[dict[str, Any]] | None = None,
    target_count: int | None = None,
) -> str:
    """Build the LLM user prompt for one article quiz.

    ``question_kinds`` selects which instruction blocks to include so a later
    on-demand generator can ask for practice-only items without paying for
    unused theory rules.

    ``existing_questions`` is a compact list (slug, type, kind, chapter, prompt)
    omitted entirely when empty so the first-bank cron prompt stays small.
    ``target_count`` replaces density-based sizing for practice top-ups.
    """
    kinds: QuestionKinds
    if question_kinds in ("both", "theory", "practice"):
        kinds = question_kinds
    else:
        kinds = "both"
    last_chapter = chapter_count or 0
    count = int(target_count) if target_count else None
    if count is not None and count <= 0:
        count = None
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
{_task_line(kinds, target_count=count)}
"""
    if count is not None:
        blocks = [header.strip(), _TARGET_COUNT_SIZING.format(n=count).strip()]
    else:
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
    existing_block = _existing_questions_block(existing_questions)
    if existing_block:
        blocks.append(existing_block)
    types = _TYPES_WITH_CLOSE if kinds != "theory" else _TYPES
    blocks.append(types.strip())
    blocks.append(_FAIR.strip())
    blocks.append(_STANDALONE.strip())
    blocks.append(_json_shape(kinds))
    blocks.append("Return ONLY valid JSON (no markdown, no code fences, no extra text).")
    return "\n\n".join(blocks)


def _existing_questions_block(items: Sequence[dict[str, Any]] | None) -> str:
    if not items:
        return ""
    lines = compact_existing_question_lines(items)
    if not lines:
        return ""
    return f"{_EXISTING_HEADER.strip()}\n{lines}"


def _task_line(kinds: QuestionKinds, *, target_count: int | None = None) -> str:
    if kinds == "theory":
        return (
            "Write a theory-only quiz question bank for this article, "
            "for native speakers of language N who are learning language T."
        )
    if kinds == "practice":
        if target_count:
            return (
                f"Write {target_count} new practice-only questions for this article, "
                "for native speakers of language N who are learning language T."
            )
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
    close_item = ""
    if kinds != "theory":
        close_item = """
    {
      "id": "close-slug",
      "chapter": 1,
      "type": "close",
      "kind": "practice",
      "prompt": "Complete with the Italian definite article.",
      "explain": "`la` marks feminine singular.",
      "sentence": "___ casa è grande.",
      "correct": "La"
    },"""
    return f"""JSON shape:
{{
  "weight": "none" | "light" | "standard" | "heavy",
  "questions": [
    {{
      "id": "stable-slug",
      "chapter": 0,
      "type": "mcq",
      {mcq_kind},
      "prompt": "Which Italian article is feminine singular, `la` or `il`?",
      "explain": "`la` marks feminine singular.",
      "choices": [{{"id": "a", "text": "..."}}, {{"id": "b", "text": "..."}}, {{"id": "c", "text": "..."}}, {{"id": "d", "text": "..."}}],
      "correct_id": "c"
    }},
    {{
      "id": "another-slug",
      "chapter": 1,
      "type": "match",
      {match_kind},
      "prompt": "...",
      "explain": "...",
      "pairs": [{{"left": "T form", "right": "N gloss"}}, {{"left": "...", "right": "..."}}, {{"left": "...", "right": "..."}}]
    }},{close_item}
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
