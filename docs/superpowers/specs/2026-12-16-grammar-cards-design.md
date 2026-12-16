# Grammar cards

## Why

Talivo is about cards: preset decks are the curriculum, custom cards the personal layer. The Course
is a second product beside them. Its grammar points are read once (`user_grammar.is_read`) and
never come back, so grammar is forgotten the way words would be without the Leitner bins.

Goal: every grammar point is a card in the learner's deck, reviewed in the same lessons and bins as
word cards, drawn with the same card UI, and printable beside the word cards. The game of goose
stays: it is the map of the grammar cards.

Non-goals: a second deck or a separate grammar review screen; dropping the articles (they stay
behind "Read more").

## Does today's content fit a card?

Measured in production (December 2026):

| | Today | A card face holds |
|---|---|---|
| Article (`grammar_catalog.text`) | 2,200 characters on average, 1,100 to 5,700, about 3 chapters and a table | about 650 characters |
| YAML `description` | about 105 characters, at most 165 | fits, but it describes the topic and doesn't state the rule |
| YAML `example` | about 26 characters, one sentence, no translation | too little on its own |
| Quiz bank (`grammar_question`) | about 15 per point: mcq theory and practice, cloze, match, order | one question per face |

So **the article does not fit, and neither do its chapters**. Chapters are uneven, and the first one
is often an introduction ("A Smoother Sound") with no rule in it. The quiz bank fits the back as it
is.

### Content changes

1. **A card text per point, made from the article.** It's a new structured field, kept per article
   version like the quiz (`grammar_article.card` JSON, mirrored onto `grammar_catalog.card`):
   - `title`: at most 40 characters (the article title, shortened when needed)
   - `rule`: the rule in at most 2 sentences and 220 characters, in the native language,
     stating what to do and not what the topic is
   - either `table` (at most 5 rows × 3 columns, cells of at most 18 characters, e.g. *il / lo / l'*
     with what each goes before) or `examples` (3 or 4 sentences, each at most 60 characters,
     with a translation)
   - `audio`: true for phonology points (intonation, stress), which play their examples
   
   It's written by a new step after `grammar_articles` in the nightly article job, through
   `lfd-llm`, and checked against the limits above. A text that doesn't fit is made again, never cut
   off. The article stays the source and the card is its summary.
2. **Intro points are not cards.** Points such as "Italian Grammar Overview" or "Introduction to the
   Italian Language Family" have no rule to practise. A `kind` on the catalog row (`rule` or
   `intro`) keeps them on the board as reading squares (the article opens) and out of the deck.
3. **Points too big for one card get split.** When the card step can't fit a point within the limits
   (a full conjugation, a case system), it marks the point `too_big`, and the catalog YAML for that
   pair splits it into sub-points (one tense or one case each) that become separate squares and
   cards. I expect about 10–20% of points; the admin lists them.
4. **Questions are tagged for print.** Match and order questions need a screen. A `printable` flag
   (mcq and cloze with a short prompt) picks the questions for the printed back.

## The card

Same width as a word card and same look (`TurnableCard`, `talivoTurnableCardDecoration`). The
shape is fixed at 1 : √2, the A paper ratio. With the limits above, a face never scrolls.

Two faces, like a word card's face pair (`DictionaryFlashcardFacePair`):

```text
 RULE FACE                              QUESTION FACE
┌──────────────────────────────┐       ┌──────────────────────────────┐
│ A1 · Articles            ★   │       │ A1 · Articles                │
│                              │       │                              │
│ The masculine "the"          │       │ Choose the article:          │
│                              │       │                              │
│ il before most consonants,   │       │      ___ zaino               │
│ lo before s+consonant, z, gn,│       │                              │
│ ps; l' before a vowel.       │       │   ( il )  ( lo )  ( l' )     │
│                              │       │                              │
│  il   │ most consonants │ il libro  │                              │
│  lo   │ s+cons., z, gn  │ lo zio    │                              │
│  l'   │ vowel           │ l'amico   │                              │
│                              │       │                              │
│ Read more ›                  │       │ 3 of 15 · flip for the rule  │
└──────────────────────────────┘       └──────────────────────────────┘
```

- **The rule face** shows `card.title`, `card.rule` and `card.table` or `card.examples` (plus an
  audio button for `card.audio`). "Read more" opens the existing paged article
  (`grammar_article_paged_view.dart`).
- **The question face** shows one question from the bank, using the existing question bodies
  (`grammar_article_quiz_bodies.dart`, `grammar_article_quiz_page_close.dart`), and after
  answering, its `explain`.

### Which face comes first

The same rule as word cards: new cards teach, learned cards test.

- **New** (discovery): the rule face first. Flipping shows a question to try at once.
- **In review**: the question face first. Answering flips the card to the rule face as feedback, so
  a wrong answer shows the rule straight away.

### Which question goes on the back

Your guess was a random question on the subject. Yes, but **a weighted pick rather than a purely
random one**, from what `user_grammar_question` already records:

1. Questions the learner hasn't seen yet come first.
2. Then the ones they got wrong, and the longest unseen.
3. The kind follows the card's bin: in bins 1–2, mostly `theory` (recall the rule: "which article
   comes before z?"); from bin 3 up, mostly `practice` (apply it: cloze, order).
4. Never the same question twice in a row for a card.

With about 15 questions a point, a card can go through every bin without repeating itself much,
and the bank already covers both kinds.

## In the deck

- `user_grammar` gets the Leitner fields of `user_lemma_script`: `leitner_bin`, `next_review_at`,
  `last_review_time`, `graduated_at`. `is_read` becomes "added to the deck" (a migration keeps
  everything already read as added, in bin 1).
- A card is added when the learner opens its square and finishes the rule face (its discovery), or
  in bulk when they pick a level preset that includes grammar (see Presets).
- Answering right moves it up one bin, wrong sends it back to bin 1: the same function as word
  cards (`srs_service.py`).
- **Lessons mix them.** `lesson_service/generation.py` adds a new exercise type `GRAMMAR_CARD` and
  takes at most one due grammar card per 6–8 word cards. When a grammar card is in a lesson, its
  tagged words (`grammar_catalog_lemma`) are preferred for the rest of the lesson, so the rule is
  seen in use straight after.
- The Cards tab (dictionary) shows grammar cards too, under a "Grammar" filter, with the same swipe
  and flip.

## The game of goose

Kept as it is: the levels (A1–C2), the categories, the trail. What changes:

- **A square is a card.** Tapping it opens the card (rule face) in a drawer instead of the article.
  Finishing it adds the card to the deck.
- **The square's look follows the card**: locked, open, in the deck (shows its bin), graduated (gold).
  Intro squares look like reading squares and are done when read.
- **A level's progress** is the share of its rule cards graduated, not read.
- Category practice (`course_practice_filter_sheet.dart`) becomes "review these cards": a lesson of
  just that category's grammar cards, due or not.

## Presets

A level preset ("A1.1 Vocab" and the rest) gets the grammar cards of the same level and category:
picking A1.1 adds its words and its grammar cards, in board order. Custom cards stay word cards.

## Printing

- **Size A6 (105 × 148 mm)**, exactly two A7 word cards (74 × 105 mm). Four go on an A4 sheet and
  the cut lines line up with the word card sheets. Same bleed and trim as the A7 export
  (`docs/flashcard-export.md`), in a different colour band so the rule cards stand apart in the box.
- **Front:** the rule face as in the app. A QR code (the export already makes them) opens the
  article in the app.
- **Back:** three `printable` questions (theory, cloze, practice), with the answers upside down
  along the bottom edge. A random question can't be printed, so three fixed ones replace it.
- **First in the PDF export.** A "Grammar cards" option in the existing export drawer
  (`export_flashcards_drawer.dart`), and in a pack's print. Printed sets only get them if people
  use the PDF.

## Order of work

1. Card text step in the article job, and the `kind` and `too_big` checks. Run it on one pair
   (it-en) and look at every card before going further.
2. The grammar card widget (both faces, reusing the question bodies) and a goose square that opens
   it.
3. Leitner fields on `user_grammar`, the question pick, and `GRAMMAR_CARD` in lessons.
4. Presets and the Cards tab filter.
5. A6 in the PDF export.

## Open questions

- **Splitting:** whether to split `too_big` points in the YAML (more squares on the board), or let one
  square hold several cards (the board stays the same, a square has its own small stack).
  My pick: split, so the rule "one square, one card" holds.
- **Intonation and other sound points:** whether a card with audio examples is enough, or whether they
  wait for a speaking mode on the card ("say it, then hear it").
