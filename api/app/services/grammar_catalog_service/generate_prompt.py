"""Gemini prompt for a native–learning grammar catalog YAML."""
from __future__ import annotations

_STYLE_SAMPLE = """\
phonology.intonation.information_question:
  description: Recognising and producing the rising/interrogative contour used to ask for information in simple questions.
  example: Scusi, dov'è l'ufficio?
  cefr: A1
morphology.article.definite_forms:
  description: Using definite articles with common nouns and recognising their main selection contexts.
  example: Il libro è sul tavolo.
  cefr: A1
syntax.word_order.main_clause_v2:
  description: Main clauses are typically verb-second (V2): the finite verb is in position 2 regardless of what is in position 1.
  example: Vandaag lees ik een boek.
  cefr: A1
"""


def build_catalog_generation_prompt(
    *,
    native_name: str,
    learning_name: str,
    native_code: str,
    learning_code: str,
    count: int,
) -> str:
    """Prompt the model to emit at least ``count`` catalog lessons for one pair."""
    return f"""You are writing the grammar catalog for a language-learning app.

Pair:
- Native language N (learners already speak this): {native_name} (code {native_code})
- Learning language T (what they are studying): {learning_name} (code {learning_code})

Task:
Write a complete curriculum of T for speakers of N — not a generic T syllabus reused for every native language, and not a thin outline.
Each lesson is one independently learnable grammar/usage point — not trivia, not near-duplicates, not meta commentary about the app.

Size:
- At least {count} lessons. That number is a floor, not a target or a budget. Write as many as T actually needs (120, 180, 250 are all fine). Never stop early to hit a round number.
- Coverage beats compactness. If the full system of T needs more tiles, add them.

Exhaustive coverage (everything belongs somewhere):
- If T has a distinction learners must produce or recognise (case, number, gender, person, tense, aspect, mood, evidentiality, honorifics, word order, articles, prepositions, …), it appears in the catalog.
- One lesson = one point. If a topic is too much for one article, split it into sibling lessons. Do not cram a whole paradigm into a single tile.
- Paradigm cells: when T inflects for several dimensions, do not cover only one slice. Bad: accusative singular and locative singular with no matching plurals. Good: split by the cells learners need (case_accusative_singular and case_accusative_plural, present_1sg and present_3pl, …). Missing a productive cell is a bug.
- Split rather than skip: two short lessons beat one lesson that only shows the singular, the present, or the 3rd person.

Contrastive layout (this pair, not T-in-the-abstract):
- What is early vs late depends on N. Speakers of different languages need different T catalogs.
- Include points that are new, contrastive, or high-transfer risk for N→T.
- Compress or omit only what is truly the same in N and T (safe transfer: shared script, identical word order, cognate morphology with no trap). Never omit part of T's own system because a related lesson already exists (singular does not replace plural).
- Reallocate depth, not completeness: if N and T are typologically distant, spend more tiles on introduction/phonology/orthography; if they are close, spend more on true differences and false friends — still cover the rest of T.
- Example of the intended difference: Japanese for English speakers is not the same course as Japanese for Chinese speakers (script, particles, word order, honorifics, what can be taken as given).

Style of existing catalogs (English-native samples about other languages — match the grain, not the language of the descriptions):

{_STYLE_SAMPLE}

Fields per lesson:
- name: dotted id, 2–4 lowercase snake_case segments, ASCII. First segment MUST be one of:
  introduction, phonology, orthography, morphology, syntax, lexicon_semantics, pragmatics, discourse
  Pattern: category.subtopic.specific_point (example: morphology.verbs.present_tense_regular).
  Prefer letter-led segments (numbers_1_to_10); digits in a later segment are ok (1_to_10).
  Use introduction only when T truly needs a briefing (script, diglossia, writing direction); 0–4 lessons max.
- description: 1–2 sentences written IN {native_name}, about this feature OF {learning_name}. Specific and pedagogical. Do not write the description in {learning_name} unless N and T are the same language.
- example: one short authentic sentence in {learning_name}. If N and T use different scripts, you may add a brief {native_name} gloss in parentheses.
- cefr: exactly one of A1, A2, B1, B2, C1, C2

Spread (not a rigid quota, but hit every combo with at least a couple of lessons where it makes sense):
- At least {count} lessons; more whenever coverage needs it.
- Roughly even A1–B2 (a bit more A1/A2 than C1/C2). Aim near: A1 ~20%, A2 ~20%, B1 ~18%, B2 ~18%, C1 ~14%, C2 ~10%.
- At A1–B2 include several lessons in phonology, orthography, morphology, syntax, lexicon_semantics, pragmatics, and discourse.
- Morphology and syntax may be denser (especially when splitting paradigms); still keep the other categories alive at each of those levels.
- Prefer points where speakers of {native_name} typically transfer, confuse, or miss something in {learning_name}, while still covering every core subsystem of T.

Constraints:
- Unique names. No English metalanguage in description if N is not English.
- No emojis, no markdown fences, no commentary.
- Every lesson must be worth a Learn-tab tile.

Return ONLY valid JSON (no markdown, no code fences) in this shape:
{{"features":[{{"name":"morphology.article.definite_forms","description":"...","example":"...","cefr":"A1"}}]}}
"""
