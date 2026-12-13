# Vocab packs: right senses, no grammar-only cards, a fixed order

## Why

A learner should meet the words of a pack in a sensible, fixed order, and the first
pack should hold the meanings a beginner needs. Today lessons draw new cards at random,
nothing stores an order, and A1.1 holds a few wrong senses (the `have` of "I have
played" instead of "I have a dog").

## Goals

- Every pack keeps exactly 200 cards.
- A card is a meaning other languages have a word for. Meanings that are only English
  grammar are deleted (they belong in grammar articles).
- Each card has a stored position and topic group in its pack.
- Lessons introduce new cards in that order; exports and the dictionary default to it.

Not in scope: merging every near-duplicate sense, re-levelling cards, the app's pack UI.

## Approaches

1. **Position and group on the card-in-pack link (`concept_topic`)**: chosen. A card's
   place belongs to the pack it is in, user decks simply have no position, and one
   sort (`pack, position`) serves lessons, exports and the dictionary.
2. Position on the card itself: simpler, but a card can sit in several decks and a
   global order has no meaning for user decks.
3. Order computed on the fly (topic name, word frequency): nothing to store, but the
   hand-picked A1.1 order and any later manual fix cannot be expressed.

## Design

**Data model.** `concept_topic` gets `position` (int, nullable) and `group_name`
(text, nullable). One Alembic migration. Pack cards get 1..200; cards in other decks
stay null.

**Order logic.** Level (A1..C2), pack number, then position. Position runs group by
group, in the order the groups were laid out in the December 2026 review; within a
group, the most common word first (the order of that review's list). A1.1 keeps its
hand-picked order: pronouns, core verbs, linking words, greetings, numbers, verbs,
adjectives, people, home, food, town, time.

**New cards.** A card added to a level joins the end of its last pack (as today), with
the next position.

**Lessons.** New cards are taken in pack order instead of at random: the lowest
unlearned positions of the selected decks first. Cards without a position (user decks)
keep today's random draw, after the ordered ones. The existing rule "scripts in
learning order first" stays on top.

**Exports and dictionary.** Exports list cards in pack order. The dictionary gets a
`pack` sort and uses it by default when a pack filter is set; alphabetical, recent and
random stay.

**Data pass.** One script, dry run unless `--apply`, run on staging first, then
production. It reads the live packs, prints every change and the resulting pack sizes,
and refuses to apply unless every pack is at 200.

Deleted (grammar only): `have` "used with a past participle", `most` superlative
marker, `more` comparative marker, `any` "any better". Exact duplicates found in the
same level are deleted to make room (e.g. `behind` twice in A1.4).

New A1 cards, missing today: `it`, `not`, `in` (preposition), `at`, `to`, `from`, `of`.
A2 gets one new card for the deleted `any`.

A1 moves (all packs stay at 200):

| Word | Into A1.1 | Out of A1.1, to |
|---|---|---|
| have | to own (from A1.3) | auxiliary: deleted |
| get | to receive (from A1.3) | to arrive at: A1.3, direction and movement |
| work | to have a job (from A1.5) | a machine works: A1.5 |
| who | question word (from A1.2) | relative "the man who": A1.5, grammar words |
| her | "her book" (from A1.5) | "I see her": A1.5, with him, them, us |
| like | to enjoy (from A1.4) | similar to: A1.4 |
| long | long road (from A1.2) | a long time: A1.2, time words |
| open | to open (from A1.4) | not closed: A1.4 |
| it, not | new | `telephone` to A1.4 (phone and internet), `street` to A1.5 (town and buildings) |

Fill-ins elsewhere: `at` to A1.2 (clock and time of day), `to` to A1.3 (direction and
movement), `in` and `from` to A1.4 (position and place), `of` to A1.5 (grammar words).

## Left to the builder

- The exact duplicate list per level, from the live data (the dry run shows it).
- Which A2 word fills the slot of the deleted `any`.
- Meanings and example sentences for the new cards; translations come from the nightly
  prefill.
