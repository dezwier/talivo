"""Gemini prompt for a native–learning grammar catalog YAML."""
from __future__ import annotations

_STYLE_SAMPLE = """\
introduction.language.family:
  description: Italian is a Romance language, close to French and Spanish, with gendered nouns and rich verb inflection.
  example: L'italiano è una lingua romanza.
  cefr: A1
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

Pair: native N = {native_name} ({native_code}); learning T = {learning_name} ({learning_code}).
A complete curriculum of T for speakers of N — not a generic T syllabus, not a thin outline.

Return ONLY JSON (no markdown, no fences, no commentary):
{{"features":[{{"name":"introduction.language.family","description":"...","example":"...","cefr":"A1"}}]}}

Count: at least {count} lessons. Floor, not a budget — write more if T needs it (120, 180, 250 are fine). Never stop early to hit a round number.

Opening (always, A1, names starting with introduction. — typically 3–6 tiles; more if script or diglossia needs it):
The course must start with a gentle briefing, never a specific ending or construction.
Separate lessons covering:
- what kind of language T is (family, morphological type: isolating / inflecting / agglutinative, …)
- what is special or surprising about T for speakers of N
- what learning T from N is like (easy transfers vs hard traps, overall difficulty shape)
Then A1 sounds/script if needed, then a high-level grammar map (e.g. "nouns inflect for case") before any specific paradigm cell.

Coverage: every productive T distinction (case, number, gender, person, tense, aspect, mood, articles, word order, …) appears somewhere. One independently learnable point per lesson; if a topic is too big, split. Missing a paradigm cell is a bug (accusative singular without accusative plural). Compress only true N=T identity (safe transfer). Never skip a T cell because a sibling lesson exists.

Contrastive: early vs hard depends on N (Japanese for English speakers ≠ Japanese for Chinese speakers). Distant pairs: more intro/sound/script tiles. Close pairs: more false friends — still cover the rest of T.

Name: category.subtopic.point, 2–4 ASCII snake_case segments. Category MUST be one of:
introduction, phonology, orthography, morphology, syntax, lexicon_semantics, pragmatics, discourse
Prefer letter-led segments; a later segment may start with a digit (1_to_10).
Within a topic, simpler first: singular before plural, 1_9 before 11_19, nominative before other cases.

description: 1–2 sentences IN {native_name} about this feature OF {learning_name} (not in T unless N=T). No English metalanguage if N is not English.
example: one short authentic T sentence (optional brief N gloss in parentheses if scripts differ).
cefr: exactly A1, A2, B1, B2, C1, or C2.

Spread is mandatory: every CEFR level A1, A2, B1, B2, C1, and C2 must appear. Roughly A1 20%, A2 20%, B1 18%, B2 18%, C1 14%, C2 10% (at least 8 C2 lessons). Zero C2 is a reject — do not stop at C1. At A1–B2 keep phonology, orthography, morphology, syntax, lexicon_semantics, pragmatics, and discourse alive. Morphology/syntax may be denser from splitting.

Constraints: unique names; no emojis; every lesson is a Learn-tab tile.

Grain (match this specificity, not the languages):
{_STYLE_SAMPLE}
"""


def build_catalog_repair_prompt(
    *,
    native_name: str,
    learning_name: str,
    native_code: str,
    learning_code: str,
    error: str,
    existing_names: list[str],
    count: int,
) -> str:
    """Ask for extra lessons that fix a rejected catalog (missing C2, categories, …)."""
    names = ", ".join(existing_names[:200])
    more = "" if len(existing_names) <= 200 else f" … (+{len(existing_names) - 200} more)"
    return f"""You already wrote a grammar catalog that was rejected.

Pair: native N = {native_name} ({native_code}); learning T = {learning_name} ({learning_code}).
Rejection: {error}
Target size is still at least {count} lessons after the merge.

Return ONLY JSON of ADDITIONAL lessons that fix the gap (same shape as before):
{{"features":[{{"name":"morphology.verb.rare_aspect","description":"...","example":"...","cefr":"C2"}}]}}

Do not repeat these names: {names}{more}

If CEFR levels are missing, write at least 8 new lessons per missing level (C2 = advanced T: literary register, rare constructions, nuance for speakers of N).
If core categories are missing, write several lessons in each missing category.
If the catalog is too small, add lessons until the merge is at least {count}.

name: category.subtopic.point. Category MUST be one of:
introduction, phonology, orthography, morphology, syntax, lexicon_semantics, pragmatics, discourse
description: 1–2 sentences IN {native_name} about this feature OF {learning_name}.
example: one short authentic T sentence.
cefr: exactly A1, A2, B1, B2, C1, or C2.
"""
