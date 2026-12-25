---
name: language-pack-order
description: Give one learning language its own order of the words in a CEFR level of Talivo (which cards are in A1.1, A1.2, ...), with word corrections. Use when asked to reorder a level for a language, to "do for X what was done for Japanese A1", or to redo an existing language order.
---

# A language's own pack order

Every language learns a level's cards in the shared order (`concept_topic`) unless it has its own.
A language's own order is a place per card (`lemma.pack_place`) plus the list of the level's packs
(`pack_language_order`); `api/app/services/pack_view.py` explains what learners then see. Japanese
A1 was the first (migration 235, 25 December 2026). The design is in
`docs/superpowers/specs/2026-12-25-pack-order-per-language-design.md`.

The order is made by Claude in a session and delivered as files. There is no ordering prompt in
the app, and the generation model and its prompts are never touched.

Rules that hold for every language:

- Cards move only inside their level. A pack holds 100 places.
- Do one language and one level at a time, and only a level whose cards all have a lemma in that
  language. If some are missing, ask the owner to fill them first.
- Work from production data. Staging is an older copy and its words differ.
- Nothing is written to a database by hand. The order and the corrections are committed files
  that a migration applies, on staging first.

## What you need

- `TALIVO_HOST` (production: `https://archipelago-production.up.railway.app`) and
  `API_CLIENT_SECRET` in the environment. Never print the key or put it in a file.
- The language's code as Talivo stores it (Japanese is `jp`, not `ja`): `GET /api/v1/languages`.
- A work folder outside the repo, called `<work>` below.

The scripts are next to this file.

## Steps

1. **Read the cards.** `python cards.py fetch <work> <language> <band>` writes `cards.json` and
   says how many cards have no word or more than one. Stop if any card has none.

2. **Adapt the rubric.** Copy `rubric.md` to `<work>` and rewrite it for the language: its name,
   the beginner textbooks or exams that define "early" for it, and about 15 fixed example words
   with their ratings, spread over the whole scale. Keep the 26 group names and the output format.
   Say what must not lower a rating (for Japanese: difficult kanji on a very common word).

3. **Rate every word twice.** `python cards.py batch <work>` writes two rounds of batches of 145
   cards, each round mixed differently. Give each batch to its own fresh subagent with the rubric
   and nothing else; it writes `out_r<round>_<n>.tsv`. A rater judges the word on the card for a
   learner of that language, not the English idea.

4. **Combine.** `python cards.py combine <work>` writes `rated.json` and lists the cards whose two
   ratings are 3 or more apart. Look at those yourself and settle them by editing the two ratings
   in `rated.json`. For Japanese A1, 965 of 1,000 cards were within one point.

5. **Decide the corrections yourself.** The raters propose a replacement where a word looks wrong.
   Do not take the proposals as they come: of 121 proposals for Japanese, 32 were kept. Keep a
   replacement when the word is a mistake for the meaning and part of speech, or clearly not the
   everyday word (列車 for "train", ミルク for "milk"). Drop it when the card's word is acceptable
   or the change is a matter of taste. Write `<work>/corrections.csv` with the columns of
   `api/app/data/lemma_corrections/jp_A1.csv`: `concept_id, english, old_text, text`, one column
   per other script of the language, `ipa, description, example_sentence, score`.
   - `old_text` is the word on the card now, exactly as `cards.json` has it. That is the word
     learners see, which can be the newest model's version over an older stored word; the loader
     matches either. A lemma that shows it in neither is left alone and named in the deploy log.
   - Give every script the language has, including a hidden reading script: Japanese audio is
     spoken from `hiragana`, so a correction without it would keep the old sound.
   - The example sentence must contain the new word; the description is in the learning language.
   - `score` is your rating of the corrected word on the rubric's scale.
   - A corrected lemma becomes a hand-typed one: its stored model versions and the forms generated
     for the old word are removed, so every learner sees the correction and the model never
     remakes it. Correct only what is wrong; tell the owner how many cards this touches.

6. **Judge the repeated words.** Many languages put one word on several cards (見る for look, see
   and watch). List the repeats (group `rated.json` by word after applying the corrections) and
   write `<work>/judgments.json`:
   - `second_meanings`: the card teaches another meaning of the same word (高い "high" next to
     "expensive"). It is placed right after the first card.
   - `different_words`: written the same by accident (空 sky, 空 empty). Placed on its own score.
   - Everything else is the same meaning again and goes to the end of the level.
   `api/app/data/pack_orders/jp_A1.judgments.json` is the Japanese example.

7. **Build the order.** `python build_order.py <work> <language> <band>` writes
   `<work>/<language>_<band>.csv` and prints the checks. Read them:
   - must-have words after place 200: each one needs a reason (Japanese "you", あなた, is rarely
     used, so it stayed late) or a fix;
   - no set over more than one pack;
   - words twice in the first 200 are all second meanings.
   Then read the first 300 words as a learner would. If a pack reads wrong, change the inputs (a
   rating, a judgment, the topic list in `build_order.py`), never the output file by hand.

8. **Show the owner before building.** The first three packs block by block, the corrections with
   old and new word, the biggest movers, and the repeats at the end. Wait for their yes.

9. **Ship it.**
   - Copy the order to `api/app/data/pack_orders/<language>_<band>.csv`, the corrections to
     `api/app/data/lemma_corrections/<language>_<band>.csv`, the judgments next to the order.
   - Add a migration after the latest one that calls `apply_corrections` and then `apply_order`
     from `api/app/services/pack_order_load.py`, as `load()` in
     `api/alembic/versions/235_pack_language_order.py` does. No schema change is needed.
   - Add the language's files to `test_shipped_japanese_a1_files_agree` in
     `api/tests/test_pack_order_load.py`, or a copy of it.
   - Run `python -m pytest tests` in `api/`, push to `development`, and check staging: read pack 1
     as a learner of the language (logged in, or compare `pack_links` in a shell) against the
     first 100 lines of the file, and check every corrected card shows its new word. The deploy log prints how many words were corrected and placed
     and every card left alone.
   - Production only when the owner asks.

## Redoing an order

Run the steps again and ship a new migration with the new file: `apply_order` replaces the
language's places for the level. Learners keep their progress; a card they already study stays in
their reviews when it moves to a pack they do not follow, as long as they follow the pack it has
in the shared order. A second re-order can break that for some cards: say so before redoing one.

## What does not change

Other languages, other levels, the shared order, admin screens (they show the shared order), and
the Flutter app. A lemma made after the order has no place and sits at the end of the level's last
pack until the order is redone.
