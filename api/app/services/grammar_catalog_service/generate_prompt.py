"""LLM prompt for a native–learning grammar catalog YAML."""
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
    """Prompt the model for one pair's course: about ``count`` lessons, in teaching order."""
    most = count + count // 5
    return f"""You are planning the grammar course of a language-learning app.

Pair: native N = {native_name} ({native_code}); learning T = {learning_name} ({learning_code}).
The course teaches all of T's grammar to speakers of N, from the first lesson to C2: a course for
speakers of N, not a generic T syllabus. Each lesson becomes a short reading (about 350 words and
its tables) and a quiz. The app shows the lessons in your order and unlocks them one at a time.

Return ONLY JSON (no markdown, no fences, no commentary):
{{"features":[{{"name":"introduction.language.family","cefr":"A1","description":"...","example":"..."}}]}}

Size: {count} to {most} lessons. Stop when T's grammar is covered; do not pad.

Order: the list is the learning path.
- All A1 lessons first, then A2, B1, B2, C1, C2. A lesson relies only on lessons before it.
- Within a level, order by what the learner needs next, not by category: mix nouns, verbs, word
  order and usage so the learner soon builds whole sentences (basic word order, questions and
  negation early in A1, not after every case ending). Simpler first: singular before plural,
  present before past, regular before irregular.
- Open A1 with 3-5 introduction lessons (names starting with introduction.): what kind of language
  T is (family, type: isolating, inflecting, agglutinative); what is special or surprising about T
  for speakers of N; what learning T from N is like (easy transfers, hard traps); a map of T's
  grammar (e.g. "nouns change their ending for case"). Then sounds and script if T needs them.

Scope of a lesson: one point a learner can learn in one sitting, with at most two phone-width
tables. Teach forms that are learned together in one lesson (a case in singular and plural, a tense
in all persons); split where that would not fit (by declension class or verb group). Every
productive distinction of T (case, number, gender, person, tense, aspect, mood, articles, word
order, ...) is taught somewhere, with no form left out. Contrastive: what works as in N can be brief;
what is new or treacherous for speakers of N gets its own lessons (Japanese for English speakers is
not Japanese for Chinese speakers): more sound and script lessons for distant pairs, false friends
for close ones.

Levels: cefr is when a learner needs the point, by difficulty and frequency. Use all six levels,
about a fifth each at A1 and A2 and fewer towards C2, with at least 8 C2 lessons (literary
register, rare constructions, fine nuance). Teach phonology, orthography, syntax,
lexicon_semantics, pragmatics and discourse at every level up to B2, not only morphology.

Each lesson:
- name: category.topic.point, 2-4 lowercase ASCII snake_case segments, unique; a later segment
  may start with a digit (1_to_10). category is one of: introduction, phonology, orthography,
  morphology, syntax, lexicon_semantics, pragmatics, discourse. Lessons on one topic share their
  first two segments (morphology.noun.accusative, morphology.noun.genitive).
- cefr: A1, A2, B1, B2, C1 or C2.
- description: 1-2 sentences IN {native_name} saying exactly what the lesson covers (which forms,
  which rule), about this feature OF {learning_name}. It tells the lesson writer the scope.
- example: one short natural T sentence that shows the point.

Grain (match the specificity, not the languages):
{_STYLE_SAMPLE}"""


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
Each new lesson comes after the existing lessons of its level, so it may rely on them.
"""
