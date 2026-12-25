# Vocab packs: an order per learning language, starting with Japanese A1

## Why

Every language teaches the same cards in the same order, and that order was laid out with
English in mind. "Hungry" is word 6 of A1.1 everywhere; in Japanese it is the phrase
お腹が空く, far too heavy for a sixth word, while 先生 (teacher) waits until A1.8. A learner
should meet the words that come first in the language they learn.

A dry run on the 1,000 A1 cards of staging (929 have a Japanese word) showed that a
reorder moves the right words: 344 cards moved three packs or more, お腹が空く went to
pack 8, 先生, 学生 and 美味しい into the first 100.

## Goals

- A language can have its own order of a CEFR level. A pack of that language is then
  "the next 100 of its list": A1.1 holds places 1 to 100, A1.2 places 101 to 200.
- Lessons, the dictionary, exports, the Premium preview and the free and Premium split
  all see the same packs for that language.
- A language without its own order behaves exactly as today.
- Japanese A1 is the first language and level with its own order.

Not in scope: moving words between levels, any other language or level, fixing
translations (the dry run left 272 notes, a separate review), leaving cards out of a
language's course, the admin and nightly jobs (they keep working on the shared packs),
changes to the Flutter app.

Would make this a failure: a card that a lesson draws from A1.1 while the dictionary
files it under A1.8; a free learner who gets cards of a Premium pack, or loses cards of
the free one; a learner whose order shifts without a release.

## What the investigation found

- A pack is a public deck named `A1.3 Vocab`. Which cards it holds and in what order is
  stored once, for all languages, on the card-in-deck link (`concept_topic.position`).
  Every A1 card sits in exactly one pack.
- Each A1 card has at most one Japanese lemma (929 with one, 71 with none). A place on
  the lemma is therefore unambiguous.
- Learner-facing code reads pack membership or order in these places:
  1. the card filter behind lessons, the dictionary, statistics, the due-cards count and
     exports (`filter_service.queries.apply_topic_filter`);
  2. the pack order (`concept_service.pack_order`: `pack_keys`, `pack_sort_key_subquery`,
     `pack_positions`), used by lessons, the dictionary's pack sort and exports;
  3. the free and Premium split (`pack_access`: `locked_concept_ids_query`, `drop_locked`,
     `free_pack_progress`);
  4. the Premium preview (`pack_preview`);
  5. the pack label on a card (`dictionary_service._preload_topic_info_for_concepts`,
     `flashcard_service.card_meta`);
  6. the Course's example words of a level (`course_service.vocabulary`), order only.
- Lessons know the learning language. The card filter does not: it gets the visible
  languages. The viewer's profile has one learning language (`user.lang_learning`).
- Admin screens, the nightly fill-in, the pack twins rule and "new cards join the last
  pack" all work on the shared packs and do not depend on a learner's language.
- Staging is a scrubbed copy of production, so card ids are the same on both.

## Approaches

1. **A place on the lemma, read through one shared view**: chosen. The lemma is already
   "this card in this language". One function gives "the packs as this language sees
   them"; every reader above asks that function instead of the deck table. The shared
   deck table stays the truth for languages without an own order and for admin work.
2. A second set of decks per language (a Japanese `A1.1 Vocab` next to the shared one):
   membership and order would keep working unchanged, but every place that lists packs
   (the free and Premium split, the last-pack rule, twins, admin charts, nightly jobs)
   would see two of each pack and a card would sit in two packs at once. More places
   to get wrong, and they fail silently.
3. A separate table of places: the same as 1 with one more join. Its only gain is a
   history of orders, which the committed order files already give.

## Design

**Data.** `lemma.pack_place` (int, nullable): the card's place in its level for that
language, counted from 1. A small table `pack_language_order (language_code, band)`
says which language has its own order for which level. One Alembic migration adds
both, with an index on `(language_code, pack_place)`.

**Rule.** For a language and level listed in `pack_language_order`:
- the level is the one of the card's shared pack (unchanged);
- the pack is `ceil(pack_place / 100)` of that level, the position `pack_place`;
- a card without a place joins the last pack of the level, after the placed ones:
  a lemma made later, and a card with no lemma in the language yet (71 for Japanese).
  This mirrors today's "a new card joins the end of the last pack", and keeps A1.1
  to exactly places 1 to 100. Which cards a learner may see at all
  (`filter_service/visibility.py`) stays on the shared decks.
- inside a pack, the position shown and exported (`#3`) is the place within the pack,
  1 to 100, not the place in the level.

For every other language and level, and for every deck that is not a pack: as today.

**One view.** A new module `concept_service/pack_view.py` builds, for a learning
language, a selectable with the columns of the deck table (`concept_id`, `topic_id`,
`position`): the shared rows, with the rows of own-order levels replaced by the ones
the rule gives. Without a language, or for a language with no own order, it is the
deck table itself. The six readers above take this view in place of `ConceptTopic`.

**Which language.** `FilterConfig` gets an optional `learning_language`. Lessons set it
from their learning language. Everywhere else it is filled on the server from the
viewer's profile when absent (`resolve_filter_identity`), so the app sends nothing new.
`pack_access`, `pack_preview` and the label loaders get the language as an argument.

**The Japanese A1 order.** Made in a Claude session, not by the app: every word scored
twice in differently mixed batches; sets (numbers, weekdays, months, seasons, compass
points) scored and kept as one block; each topic cut into blocks of 8 to 12 words by
score; blocks ordered by average score and packed 100 at a time. A repeated Japanese
word keeps its best card early; a card with another meaning of that word follows it
directly, a card with the same meaning goes to the end of the level. Thirty must-have
meanings (yes, no, I, water, numbers...) have to land in the first 200, or the order
is redone.

The result is committed as `api/app/data/pack_orders/jp_A1.csv` (card id, place, the
Japanese word it was judged on, the scores) with a short note on the method. A data
migration loads it: it sets the places, adds the `pack_language_order` row, skips and
logs a card id it does not find or that has no Japanese lemma, and logs a card whose
Japanese word has changed since the order was made.

**Learners who already started.** Reviews and new cards are drawn through the same
pack filter, so a card that moves to a pack the learner does not follow would drop
out of their reviews. To prevent that, the card filter also lets through a card the
learner has already started when it sits in a selected pack on the shared decks. This
holds wherever the filter is used (lessons, due count, dictionary, exports); the label
on the card is the language's pack. New cards come from the lowest place not yet
started, so a learner in the middle of A1.1 simply continues with the new list.

**Exports and printed sets.** Every export follows the language's packs and order: the
app's flashcard exports through the card filter and the pack order, and the card shop's
print export, which takes the set's learning language (not the exporter's profile). The
shop's pack list counts cards per pack through the view for the set's language, so a
printed Japanese A1.1 holds the same 100 cards as the app's.

**Before the order is made.** The 71 A1 cards without a Japanese lemma (all in today's
packs 7 to 10: in, from, know, remember, new, holiday, work...) are filled in first with
the existing lemma job, and the Japanese words the dry run marked as clearly wrong or
unusual are corrected first, so every card is scored on the word it will keep. The order
is a file and can be made again later at little cost.

**Roll-out.** `development` deploys to staging: the migration runs there first. Check
Japanese on the phone against staging (first lesson, dictionary by pack, free and
Premium split, export). Then promote to production.

## Tests

- The view: a language without own order returns the deck table's rows; with own
  order, place 100 is in pack 1 and place 101 in pack 2; a lemma without a place and
  a card without a lemma are in the last pack.
- One agreement test for Japanese, for a learner who has started nothing: the cards of
  A1.1 are the same set in a lesson's candidates, the dictionary's pack filter, the
  free pack's progress count and the export, and the dictionary labels each of them
  `A1.1 Vocab`.
- A learner who started a card that then moved from A1.1 to A1.8 and follows only
  A1.1 still gets it in reviews and in the due count.
- A free learner of Japanese cannot start a card of place 101 and can start place 100.
- Another language (Dutch) gives the same results as before the change in the existing
  lesson, dictionary and pack-access tests.

## Left to the builder

- How the view is written so it runs on Postgres and on the SQLite of the tests (the
  existing pack order uses a CASE over the pack ids for that reason).
- Whether the topic list's card count per pack needs the view (packs stay at 100 except
  the last one).
- The exact file layout of the order's method note.

## As built (2026-12-25)

Three points differ from the text above; the code is the reference.

- `pack_language_order` has one row per pack of an ordered level (`language_code`, `topic_id`, `band`, `first_place`, `is_last`), not one per language and level. The packs as a language sees them can then be read in plain SQL (`api/app/services/pack_view.py`, `pack_links(language)`).
- Which cards are in a learner's dictionary also follows the language's packs (`filter_service/visibility.py`). Without this, a learner who follows A1.1 only would see just the cards that are in A1.1 in both orders. A card they already learn stays theirs through the pack it has in the shared order. The due-cards count over all users (notifications) counts learners of an ordered language one by one, so it matches their lessons.
- Japanese audio is spoken from the hidden reading script, so each correction also sets the hiragana reading. A card without a place sits at position 101 of the level's last pack.
- A corrected lemma becomes a hand-typed lemma: its stored model versions are removed, with the forms generated for the old word. Otherwise a version that happens to hold the same text would make the app show another model's old word, and the model would later remake the lemma. This replaces "the model version on the lemma stays" above.
- Known limit: when a language's order is loaded a second time, a card a learner studies can leave their reviews if it is then in no pack they follow, in either order.

The order file is `api/app/data/pack_orders/jp_A1.csv`, the corrections are `api/app/data/lemma_corrections/jp_A1.csv`, both applied by migration 235 through `api/app/services/pack_order_load.py`.
