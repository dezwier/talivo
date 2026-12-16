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

1. **Catalog** (once per language pair): the course as about 400 atomic bits in learning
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
