---
name: language-pack-order
description: Give one learning language its own order of the words in a CEFR level of Talivo (which cards are in A1.1, A1.2, ...). Use when asked to reorder a level for a language, to "do for X what was done for Japanese A1", or to redo an existing language order.
---

# A language's own pack order

Every language learns a level's cards in the shared order (`concept_topic`) unless it has its own.
A language's own order is a place per card (`lemma.pack_place`) plus the list of the level's packs
(`pack_language_order`); `api/app/services/pack_view.py` explains what learners then see. Japanese
A1 was the first (migration 235, 25 December 2026), Lithuanian A1 the second (migration 238). The design is in
`docs/superpowers/specs/2026-12-25-pack-order-per-language-design.md`.

The order is made by Claude in a session and delivered as files. There is no ordering prompt in
the app, and the generation model and its prompts are never touched.

Rules that hold for every language:

- Cards move only inside their level. A pack holds 100 places.
- Do one language and one level at a time, and only a level whose cards all have a lemma in that
  language. If some are missing, ask the owner to fill them first.
- Work from production data. Staging is an older copy and its words differ.
- Run the `lemma-quality-control` skill for the language and level first. The order is made for
  the corrected words; wrong words are not this skill's job.
- Nothing is written to a database by hand. The order is a committed file that a migration
  applies, on staging first.

## What you need

- `TALIVO_HOST` (production: `https://archipelago-production.up.railway.app`) and
  `API_CLIENT_SECRET` in the environment. Never print the key or put it in a file.
- The language's code as Talivo stores it (Japanese is `jp`, not `ja`): `GET /api/v1/languages`.
- A work folder outside the repo, called `<work>` below.

The scripts are next to this file.

## Steps

1. **Read the cards.** `python cards.py fetch <work> <language> <band>` writes `cards.json` and
   says how many cards have no word or more than one. Stop if any card has none. If the
   quality-control corrections are not live on production yet, apply them to the work copy:
   `python cards.py correct <work> <corrections.csv>`.

2. **Adapt the rubric.** Copy `rubric.md` to `<work>` and rewrite it for the language: its name,
   the beginner textbooks or exams that define "early" for it, and about 15 fixed example words
   with their ratings, spread over the whole scale. Keep the 26 group names and the output format.
   Say what must not lower a rating (for Japanese: difficult kanji on a very common word; for
   Lithuanian: length, diacritics or a hard declension).

3. **Rate every word twice.** `python cards.py batch <work>` writes two rounds of batches of 145
   cards, each round mixed differently. Give each batch to its own fresh subagent with the rubric
   and nothing else; it writes `out_r<round>_<n>.tsv`. A rater judges the word on the card for a
   learner of that language, not the English idea.

4. **Combine.** `python cards.py combine <work>` writes `rated.json` and lists the cards whose two
   ratings are 3 or more apart. Look at those yourself and settle them by editing the two ratings
   in `rated.json`. Within one point: 965 of 1,000 cards for Japanese A1, 977 for Lithuanian.

5. **Read the raters' flags.** A rater flags a word that looks wrong for its meaning. Each real
   one goes back to quality control: add it to that skill's corrections file (word, IPA, example,
   description), and list it in `<work>/corrections.csv` with the columns
   `concept_id, old_text, text, score`, where `score` is your rating of the corrected word on
   the rubric's scale. `build_order.py` then orders the corrected word. Flags that only say
   "two-word phrase" or "same word as another card" need no correction.

6. **Judge the repeated words.** Many languages put one word on several cards (見る for look, see
   and watch). List the repeats (group `rated.json` by word after applying the corrections) and
   write `<work>/judgments.json`:
   - `second_meanings`: the card teaches another meaning of the same word (高い "high" next to
     "expensive"). It is placed right after the first card.
   - `different_words`: written the same by accident (空 sky, 空 empty), or a second meaning that
     is much less useful than the first (Taip "as" next to Taip "yes"). Placed on its own score.
   - Everything else is the same meaning again and goes to the end of the level.
   `api/app/data/pack_orders/jp_A1.judgments.json` is the Japanese example. `sets` in the same
   file overrides a fixed set when the language names a part of speech differently (Lithuanian
   numbers are `numeral`, see `lt_A1.judgments.json`); check the printed blocks for `numbers 1-10`.

7. **Build the order.** `python build_order.py <work> <language> <band>` writes
   `<work>/<language>_<band>.csv` and prints the checks. Read them:
   - must-have words after place 200: each one needs a reason (Japanese "you", あなた, is rarely
     used, so it stayed late) or a fix;
   - no set over more than one pack;
   - words twice in the first 200 are all second meanings.
   Then read the first 300 words as a learner would. If a pack reads wrong, change the inputs (a
   rating, a judgment, the topic list in `build_order.py`), never the output file by hand.

8. **Show the owner** the first three packs block by block, the biggest movers, and the repeats
   at the end. Wait for their yes unless they already asked you to run it through.

9. **Ship it.**
   - Copy the order to `api/app/data/pack_orders/<language>_<band>.csv` and the judgments next
     to it.
   - Add a migration after the quality-control one that calls `apply_order` from
     `api/app/services/pack_order_load.py`, as `api/alembic/versions/238_lt_a1_pack_order.py`.
     No schema change is needed.
   - Add a test of the files like `test_shipped_lithuanian_a1_files_agree` in
     `api/tests/test_pack_order_load.py`: every corrected word is the word that was ordered.
   - Run `python -m pytest tests` in `api/`, push to `development`, and check staging: read pack 1
     as a learner of the language (logged in, or compare `pack_links` in a shell) against the
     first 100 lines of the file. The deploy log prints how many cards were placed and every card
     left alone.
   - Production only when the owner asks.
   - Report: cards placed, how many changed pack, how many moved three packs or more, the
     repeats sent to the end, and the first words of pack 1 before and after.

## Redoing an order

Run the steps again and ship a new migration with the new file: `apply_order` replaces the
language's places for the level. Learners keep their progress; a card they already study stays in
their reviews when it moves to a pack they do not follow, as long as they follow the pack it has
in the shared order. A second re-order can break that for some cards: say so before redoing one.

## What does not change

Other languages, other levels, the shared order, admin screens (they show the shared order), and
the Flutter app. A lemma made after the order has no place and sits at the end of the level's last
pack until the order is redone.

## After a catalogue merge

Migration 240 (26 December 2026) merged 41 duplicate concepts and refilled every pack to 100
(`api/app/services/concept_merge.py`). A level then holds a few cards the order files do not
list, and no longer holds the merged ones: `renumber_language_orders` closed the gaps and put
the new cards last. So `api/app/data/pack_orders/jp_A1.csv` and `lt_A1.csv` describe the order
as loaded, not the places after the merge; redo a level's order from a fresh `cards.py fetch`
when the new cards should get a considered place.

Lithuanian A1 was redone that way (migration 241, `lt_A1_v2.csv`): the earlier ratings were
kept for every card whose word had not changed, and only the new cards and changed words were
checked (quality control) and rated twice. Japanese A1 followed (migration 242, `jp_A1_v2.csv`)
once its new cards had a word. Compare the fresh fetch with the corrections file first: a
regeneration of cards in the app had undone two earlier corrections, which 242 applies again.
