# Theory cards

## Why

Talivo is about cards: preset decks are the curriculum, custom cards the personal layer. The Course
is a second product beside them: about 100 long articles per language pair (2,200 characters on
average, up to 5,700), read once and never reviewed. Theory is forgotten the way words would be
without the Leitner bins, and an article fits neither a phone card nor a printed one.

Goal: the Course becomes a deck of **theory cards**: atomic knowledge bits (grammar, sounds,
script, word order, usage), one per card, reviewed in the same Leitner bins and lessons as word
cards, and printable at the word cards' size. The game of goose stays: one square per card.

This first step is the backend. The app follows.

## What a theory card is

- **Front (the rule):** an image, a title, the rule in one or two short sentences, and a small
  table (at most 3 rows × 3 columns) or 1–2 examples with a translation. Sound cards play their
  examples.
- **Atomic:** one fact, one form or one contrast. What needs more is several cards of one topic.
- **Back (a question):** one question from the card's bank, picked per review. The bank has as many
  distinct questions as the bit allows: 3 for a single fact, up to 12 for a contrast with several
  forms. Never paraphrases.
- **New cards show the rule first; cards in review show a question first**, and the rule after
  the answer.

Limits are tuned to an A7 print (74 × 105 mm), the word cards' size, with the image on the front:
the text of a front is at most 300 characters.

## How it is made: two prompts

1. **Catalog** (once per level of a language pair, so six calls: 600 bits are about 45,000
   output tokens, too many for one call): the course as 600 atomic bits, 100 per level, in learning
   order (more than today's 100 lessons, because each is smaller): name (`category.topic.point`), CEFR level, scope (exactly what the card teaches) and one
   example. The prompt is today's catalog prompt with the unit changed from "one reading of 350 words"
   to "one card". The introduction becomes the first A1 cards (one fact each, with questions), not
   readings.
2. **Card** (once per bit): the front, the question bank, the words used and `visual` (the scene
   the image shows: the first example's situation, or one where the rule is used; no text), in one
   JSON. Input: the bit, its neighbours in the same topic, and the words of its level's preset decks
   ("A1.1 Vocab" …), which the examples should use.

**The image** is the word cards' image prompt (a realistic square photo, no text, full bleed) with
the card's `visual` as its subject, made by the image model in its own job, so a failed image never
costs the card. Remaking a card with a new `visual` drops its image, which is then made again.

Code checks every card against the limits; a card that fails is asked for once more with the
problems listed, and stays empty if it fails again. Nothing is cut off. A check prompt and "read
more" articles can come later.

All three run as nightly jobs (`course_catalog`, `theory_cards`, `theory_images`) and from the
admin's Course tab (formerly Guides), as the article, quiz and image jobs do today.

## Data

Theory cards live in their own tables. The old Course tables (`grammar_catalog`, `grammar_article`,
`grammar_question`, `user_grammar*`) stay as they are, so app builds people have keep working; they go
once the new app is out.

- `theory_card`: the catalog and the card in one row: pair, `generation` (1, 2, … per pair),
  `step`, `name`, `cefr`, `scope`, `example`, `content` (the front as JSON) once the card is made,
  and the image (`image_path`, `image_mtime`, `image_model`) once that is made.
- `theory_question`: the bank of a card. Regenerating a card retires its old questions
  (`retired_at`) and never deletes them: exercises point at them.
- `user_theory_card`: a card in a learner's deck, with the Leitner fields of `user_lemma_script`.
- `user_course`: which generation a learner is on per pair, so a new generation never drops their
  progress.
- `exercise` gets `user_theory_card_id` and `theory_question_id`: a theory answer is an exercise in a
  lesson, like a word card's.

## Learning

- **The board** (`GET /course`): each card's step, level, topic and state: has a card yet, in the
  deck, bin, graduated, due. Locking stays in the app, as today.
- **A square** (`GET /course/cards/{id}`): the card with a picked question.
- **Review a set** (`POST /course/review`): a topic's or level's cards, or the due ones.
- **Lessons:** `POST /lessons/generate` with `include_theory` adds due theory cards to review
  lessons (about 1 per 7 word cards). `POST /lessons/complete` takes `theory_exercises`: a square
  opened and finished is a lesson with one discovery exercise, which puts the card in bin 1.
- **The question picked:** unseen first, then the last one answered wrong, then the longest unseen;
  theory questions in bins 1–2, practice from bin 3; never the same question twice in a row.
- **Leitner:** the same rule and intervals as word cards (one function for both).

## Export

The card is structured data (no markdown), so a printer needs no parsing. Each question carries
`printable` (multiple choice or fill-in with short text); a print back takes two: one theory, one
practice (a fill-in first). The A7 PDF itself comes after the app.

## Prompts

The texts below are the prompts, word for word: `{...}` are filled in by code. Static text comes
first and the card's own data last, so the model's prompt cache covers the shared part of every
call. Models count characters poorly, so every character limit also gives words, and the sample
card in the card prompt is within every limit (front 192 characters, rule 93, visual 103): the
model copies the size of what it sees more reliably than it follows numbers. Code still checks
every limit, and a card that fails is asked for once more with its problems listed.

### 1. Catalog, per level

Six calls per pair, A1 to C2, each told the names of the cards before it. Cards per level:
exactly 100 in every level (600 in all; each level is a pack that is sold). An answer with more is
cut to 100; a short level is asked for the cards it lacks ("write N more", each new card naming the
card it follows), up to four calls a level. A pair whose latest generation was made before (A1 80,
A2 80, B1 80, B2 68, C1 52, C2 40, each ±20%) gets a new generation from scratch: planned at 100 per
level it makes a better path than one patched to 100. Learners pinned to the old one stay on it. (The prompt
below is the first version; `catalog_prompt.py` holds the current one.)

```text
You are planning part of a {learning_name} course for speakers of {native_name}, in a language-learning
app. The course is a deck of theory cards, and you plan its {level} cards now.

A theory card teaches one atomic bit: one fact, one form, or one contrast that a learner can state in
at most 140 characters (about 20 words) and show with a table of at most 3 rows and 3 columns, or
one or two short sentences, beside a photo. Learners review each card on its own for weeks, so a card
makes sense without the cards around it.

Atomic means:
- One form or one contrast per card. A paradigm becomes several cards: a tense is one card for the
  singular persons and one for the plural; a case is one card per gender or number when the endings
  differ; a rule and its exception are two cards.
- Sounds and script: one sound, one letter group, or one stress rule per card.
- Word order, questions, negation, register, politeness and common usage are bits too, not only
  morphology.
- Contrastive: what works as in {native_name} gets one short card; what is new or treacherous for
  speakers of {native_name} (false friends, a missing category, a different word order) gets its own
  cards.

Order: the list is the learning path within {level}. A card relies only on cards before it. Order by
what the learner needs next, not by category: mix nouns, verbs, word order and usage, so the learner
soon builds whole sentences. Simpler first: singular before plural, present before past, regular
before irregular.
{level_rules}

Cards before {level} (the learner knows them; do not repeat them, build on them):
{earlier_names}

Write {count} to {most} cards for {level}. Stop when {level} is covered; do not pad.

Each card:
- name: category.topic.point, 2-4 lowercase ASCII snake_case segments, unique in the whole course.
  category is one of: introduction, phonology, orthography, morphology, syntax, lexicon_semantics,
  pragmatics, discourse. Cards on one topic share their first two segments
  (morphology.article.definite_il, morphology.article.definite_lo).
- cefr: {level}.
- description: IN {native_name}, at most 160 characters: exactly which form or rule the card teaches
  (the card writer gets only this), about {learning_name}.
- example: one short natural {learning_name} sentence, at most 45 characters, that shows the point.

Return ONLY JSON (no markdown, no fences, no commentary):
{"features":[{"name":"morphology.article.definite_lo","cefr":"{level}","description":"...","example":"..."}]}
```

`{level_rules}` for A1: "Open with 3-5 introduction cards (names starting with introduction.),
each one fact about {learning_name} a question can test (its family, its script, that nouns have a
gender, what is easy or hard for speakers of {native_name}), not an overview. Then sounds and script
if {learning_name} needs them." For C2: "C2 is literary register, rare constructions and fine nuance."
Other levels: empty. `{earlier_names}` is the names, comma-separated, or "none: this is the first
level".

### 2. Card

```text
You write one theory card for a language-learning app. A theory card teaches one atomic bit of a
language: one fact, one form, or one contrast. Learners review it for weeks: the front shows a photo
and the rule, the back asks one question from the card's question bank, a different one each time.
The card is also printed at 74 x 105 mm, so every limit below is hard: a card over a limit is rejected
and you are asked again.

N is the learner's language, T the language they learn. Wrap every T word, form or phrase in single
backticks in N text (example: `lo`); never mark T with italics or quotes.

FRONT
- "title": in N, at most 32 characters (about 5 words). It names the bit: "lo before s + consonant".
- "rule": in N, at most 140 characters (about 20 words), one or two sentences. Say what to do or how
  it works, not what the topic is: "Use `lo`, not `il`, before s + consonant." is right; "This card is
  about articles." is wrong.
- Then "table" or "examples", never both (the other is null or []):
  - "table": {"header": 2 or 3 cells, "rows": 1 to 3 rows of as many cells}; every cell at most 14
    characters. For forms side by side.
  - "examples": 1 or 2 of {"text": a T sentence of at most 45 characters, "translation": its N
    translation, at most 55 characters}. For a rule best seen in use.
- The front's text (title, rule, the table's cells, or the examples with their translations) is at
  most 300 characters together.
- Build the examples and the table's forms from WORDS YOU KNOW (below) where the rule allows; other
  words only when the rule needs them.
- "audio": true when the card is about sounds (pronunciation, stress, intonation): the app reads its
  examples aloud. Otherwise false.
- "words": the T words the card uses, in dictionary form.
- "visual": in English, at most 200 characters: the photo on the front. A concrete scene a camera can
  take, showing the situation of the first example, or a moment where the rule is used: people,
  objects, places, actions. No text, letters, signs, labels, speech bubbles, diagrams or symbols, and
  nothing abstract.

QUESTIONS (the back)
- "questions": as many distinct questions as this bit supports: 3 for a single fact, up to 12 for a
  contrast with several forms. Never two questions on the same claim in other words.
- Each question stands alone: the rule is on the other side of the card, out of sight.
- Prompts and explanations in N. "explain" is one sentence, at most 120 characters, saying why the
  answer is right.
- Keep prompts at most 70 characters and multiple-choice options at most 24 where you can: those
  questions can be printed on the card's back.
- Types:
  - "mcq": 4 "choices" [{"id", "text"}] and one "correct_id". For contrasts, the correct form, the
    correct sentence, error spotting.
  - "close": one T "sentence" with exactly one ___ and the one "correct" fill-in. For producing a
    form in a new example. Always "practice".
  - "match": 3 or 4 "pairs" [{"left": a T form, "right": its N use or gloss}]. For forms and uses.
  - "order": 3 to 6 "tokens" and "correct" (the same tokens in the right order). Only for word order,
    and only when one order is right.
  Every question has "id" (a short slug, unique in the card), "type", "kind", "prompt", "explain".
- Kinds: "theory" recalls the rule itself (which form, when X and not Y; no new sentence to produce);
  "practice" applies it in a new example (fill in, pick the correct sentence, spot the error, put in
  order). At least one theory question; practice in the majority when the rule can be applied.
- Fair: exactly one right answer, which a learner who knows this card's rule gets right. Wrong
  choices are mistakes a speaker of N would plausibly make (a wrong ending, N word order, a false
  friend), of similar length, never absurd, never "all/none of the above". In "close", only one word
  or form fits, and the prompt says what to fill in and gives the base word when it must be
  inflected. Vocabulary from WORDS YOU KNOW where you can; only forms you are sure are correct.

Return ONLY JSON (no markdown, no fences, no commentary), in the shape of this sample, a card for
English speakers learning Italian. Write yours for the pair below; its size is the size to aim for.
{
 "title": "il, lo or l' before a noun",
 "rule": "Masculine \"the\" is `il`, but `lo` before s + consonant, z, gn or ps, and `l'` before a vowel.",
 "table": {
  "header": [
   "Article",
   "Before",
   "Example"
  ],
  "rows": [
   [
    "il",
    "consonant",
    "il libro"
   ],
   [
    "lo",
    "s+cons., z",
    "lo zaino"
   ],
   [
    "l'",
    "vowel",
    "l'amico"
   ]
  ]
 },
 "examples": [],
 "audio": false,
 "words": [
  "libro",
  "zaino",
  "amico"
 ],
 "visual": "A schoolboy on a park bench opens his backpack and takes out a book, while a friend walks up and waves.",
 "questions": [
  {
   "id": "zaino-article",
   "type": "mcq",
   "kind": "theory",
   "prompt": "Which article goes before `zaino`?",
   "explain": "`zaino` starts with z, which takes `lo`.",
   "choices": [
    {
     "id": "a",
     "text": "il"
    },
    {
     "id": "b",
     "text": "lo"
    },
    {
     "id": "c",
     "text": "l'"
    },
    {
     "id": "d",
     "text": "la"
    }
   ],
   "correct_id": "b"
  },
  {
   "id": "studente-close",
   "type": "close",
   "kind": "practice",
   "prompt": "Fill in \"the\" (masculine).",
   "explain": "s + consonant takes `lo`.",
   "sentence": "___ studente legge.",
   "correct": "Lo"
  },
  {
   "id": "amico-correct",
   "type": "mcq",
   "kind": "practice",
   "prompt": "Which is correct?",
   "explain": "Before a vowel, `il` becomes `l'`.",
   "choices": [
    {
     "id": "a",
     "text": "il amico"
    },
    {
     "id": "b",
     "text": "lo amico"
    },
    {
     "id": "c",
     "text": "l'amico"
    },
    {
     "id": "d",
     "text": "la amico"
    }
   ],
   "correct_id": "c"
  }
 ]
}

THE CARD TO WRITE
Pair: N = {native_name}; T = {learning_name}.
Card: {name}, level {cefr}, step {step} of the course.
What it teaches: {scope}
Its example: {example}
Cards before it on this topic (the learner knows them; do not repeat them): {before}
Cards after it on this topic (leave these to their own cards): {after}
WORDS YOU KNOW ({cefr} and below): {words}
```

A retry appends:

```text
Your card was rejected:
- {problem}
- ...
Write the whole card again, as JSON in the same shape, within every limit.
```

### 3. Image

The word cards' image prompt, unchanged up to its delimiter (a realistic square photo, no text, full
bleed), then:

```text
Scene to show:

{visual}

The photo is printed small, about 4 cm wide: one clear subject, a simple background, nothing small
that matters.
```

## Cost

Prices from production's LLM log (`lfd_llm_usage`, December 2026): the text model (gpt-6.1-terra)
costs about $1 per million input tokens and $5 per million output tokens (reasoning included), fitted
on its article, quiz and lemma calls; an image (gpt-image-2.5-flare, 1024 × 1024) is $0.04.

| Prompt | Calls per pair | Tokens in / out per call | Per call | Per pair |
|---|---|---|---|---|
| Catalog | 6 levels, +1 retry now and then | ~2,500 / ~6,000 | ~$0.035 | ~$0.25 |
| Card | 400, ~15% asked again | ~2,800 / ~1,600 | ~$0.011 | ~$5 |
| Image | 400 | — | $0.04 | $16 |
| **All** | | | | **~$21** |

The card's output is about 250 tokens of front and visual plus about 190 per question (today's quizzes
spend that per question, reasoning included), for about 7 questions. Its input is about 1,800 tokens
of fixed prompt and sample, cached after the first call, plus about 1,000 for the card and its words
(more in non-Latin scripts). For comparison, today's Course costs about $2 per pair (catalog $0.05,
100 articles at $0.005, 100 quizzes at $0.016).

Images are three quarters of the cost. The jobs make cards only for pairs someone learns (about 25
today: about $530 once, for all of them); images can wait a night behind their cards, and a cheaper
image size would cut that part if the print allows it.
