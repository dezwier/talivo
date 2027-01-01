# Offline: lessons and cards without a connection

## Why

Talivo needs the API for almost everything. Without a connection the Learn hub has no lesson
to start, the Course cannot fetch its cards and the Cards tab shows at most the 20 cards of
its cold-start cache. A learner on a train, a flight or a bad connection cannot study. They
should be able to keep studying for a good stretch, and what they did should count once the
connection is back.

## What the learner sees

- **Learn (words and phrases).** Review, New and Practice start as usual, for each of the two
  subjects. Offline there are up to 5 Review
  lessons (10 cards each), up to 5 New lessons (4 cards each) and Practice without end. When
  Review or New has run out, its card says it needs a connection for more.
- **Course (theory).** The same: the board as it was last loaded, and New, Review and Practice
  from the theory cards kept on the device; Practice without end.
- **Symbols.** The board as it was last loaded, and New, Review and Practice from it. Drawing
  is checked by the phone when its handwriting reader is there; otherwise the learner judges
  the drawing, as now.
- **Another language.** The language being learned is kept fresh. A language studied before
  keeps what it last had, and the learner can switch to it offline: its Cards and Practice
  work at once; New and Review wait until the app has been online once after the switch. A
  language never opened on this device has nothing offline.
- **Cards.** The whole list, read-only, with text search. Filters, sorting, editing, creating,
  deleting and anything that asks the AI are off, each with a short "needs a connection" note.
- **An "Offline" note** on the hubs and the Cards tab while there is no connection. Nothing to
  switch on or off, and no download button.
- **Back online**, what was answered is sent and the lessons are topped up, without the learner
  doing anything.

## Goals

- Study for a long stretch without a connection: about 50 review cards, 20 new cards and
  practice without end, per subject.
- Nothing answered offline is lost; it reaches the API when the connection is back.
- One way of starting a lesson, online and offline.
- Less cache code than today, not more.

## Non-goals

- No creating, editing or deleting cards offline, and no queue of such changes.
- No lessons made on the device for word cards: the server keeps picking cards and making
  exercises.
- No filters or sorting on the offline Cards list.
- No offline Community, Profile statistics, shop, sign-in or purchases: they show what was
  last loaded, or their usual error.
- No download manager, no "available offline" switch per topic, no storage settings.

## Anti-goals (failure even if it works)

- A lesson answered offline is counted twice, or not at all.
- A top-up fetched before the waiting answers were sent, so the learner gets the same cards
  as due again.
- The online experience gets slower or staler: a lesson online must start as fast as now.
- Two ways of loading a lesson (one online, one offline) that drift apart.

## What exists today (read before planning)

- **Sign-in** survives offline: `AuthProvider._loadSavedUser` reads the saved session.
- **Results** already wait and retry: `LessonOutboxStore` keeps drafts and finished lessons in
  SharedPreferences, `LessonService.sendPending` sends them oldest first, and the API
  deduplicates on `client_lesson_id`. Practice never changes progress
  (`completion.py`, kind `practice`).
- **The cache** (`ApiResponseCache`): JSON strings in SharedPreferences under `api_cache_*`,
  24 hours unless the caller says otherwise (notifications a year, language scripts 18
  hours, filter topic counts 10 minutes). It holds the first page of the Cards list (20 cards, unsearched, with
  about 130 lines that patch a card in or out of that page), the profile, the topics, the
  trophies, grammar breakdowns, filter counts and notifications.
- **Word lessons** are made by the server in two calls: `POST /lessons/generate` picks the
  concepts (`max_n` is free; the app sends 10, 4 and 20), `POST /lessons/generate-exercises`
  makes the exercises for the concepts it is given. The second is plain computation, with no
  model call, and takes its wrong answers from the concepts in the same request. The result
  (`LoadedWorkout`) lives in memory only, in `learn_controller_workout_cache.dart`, keyed by
  mode and guarded by a scope key (user, languages, search text, filters; the word-type
  filter is sent with the request but missing from the key), a set of stale keys and a
  generation counter. Words and Phrases are two `LearnController`s, one per `CardKind`.
- **Review dates** are counted from each exercise's own end time (`srs_service.py`), not from
  when the lesson arrives, and an answer that ends before the card's current next review is
  ignored (`apply_leitner`). So answers sent late land as if sent at once.
- **Course lessons** are already made on the device: `CourseLessonCounts` reads the card ids
  from the board (`GET /course`), `POST /course/review` returns those cards' bodies (at most
  30 a request) and `theoryLessonExercises` builds the exercises. Each body carries one
  question, picked by the server per response (unseen first, never the one asked last).
  Example audio is made on the server at the first tap.
- **Symbol lessons** are made wholly on the device from the board (`GET /symbols`,
  `symbolLessonExercises`): no card bodies are fetched. A symbol's clip URL is asked per
  symbol (`POST /symbols/audio`) and kept in memory. The handwriting model (ML Kit, about
  20 MB per script) is downloaded at the first lesson's start; without it the lesson asks the
  learner to judge the drawing.
- **Images** are on disk (`ConceptImageCache`: 300 files, 7 days). **Audio** is streamed from
  the CDN or generated, and kept in memory only (`LemmaAudioService`).
- **Connection state**: `ConnectivityProvider` (connectivity_plus) and `NetworkException`.

## Approaches

1. **Keep packs of server-made lessons on the device (picked).** The app asks the server for
   more cards than one lesson needs, cuts them into lessons and keeps them in files. The
   server stays the only place that picks cards and makes exercises; the outbox that exists
   carries the answers back. Small, and it replaces the in-memory workout cache instead of
   adding to it.
2. **Make lessons on the device from a local copy of cards and progress.** True offline
   without limits, but the Leitner rules, the card picking and the exercise making would live
   twice, in Python and in Dart, and drift. Rejected.
3. **Answer any failed request from the last response kept for it, inside `ApiClient`.** Very
   little code, but it only covers what was opened before, a finished lesson would come back
   as the same lesson, and search or another filter has nothing kept. Rejected as the main
   mechanism.

## How (decided)

### One rule

Try the network; when it cannot be reached (`NetworkException`), use what is on the device,
whatever its age. There is no offline mode in the code: the failed request is the signal.
`ConnectivityProvider` only drives the "Offline" note and the moment to sync.

### Storage: files, no expiry

- `ApiResponseCache` keeps its name and its `get`/`set`/`clearForUser`, and writes one JSON
  file per entry under the app's support directory, in a folder per user. SharedPreferences
  loads everything at start-up and is wrong for megabytes; the Cards list of a heavy user is
  about 2,000 cards.
- The default expiry goes: an entry is returned whatever its age unless the caller passes
  one. Callers that show what is kept and then replace it with the API's answer (Cards,
  profile, topics, trophies) pass none; an expiry only mattered when that refresh failed,
  which is exactly when the kept data should stay. The two filter-sheet callers that answer
  from disk without a request (language scripts, topic counts) keep theirs, and fall back to
  the kept entry when the request fails. Entries left in SharedPreferences under `api_cache_*` are removed
  once; they are not carried over.
- Signing out removes the user's folder, as `clearForUser` does now.
- **Languages.** Everything kept for lessons and cards (packs, boards, theory cards, the
  Cards list) is a file per language pair and subject. Switching language does not delete the
  other pair's files; only the pair in use is topped up. A pair's files are used as they are
  when the learner switches to it offline, and topped up like any other once connected. The
  filters are not part of the file's name: a pack fetched for other filters is replaced.
- The lesson outbox stays where it is.

### Word lessons: a pack per mode

A pack is what the device keeps for one mode of one subject (Words, Phrases): the lessons
still to do, the scope it was fetched for (today's scope key, with the word-type filter
added) and when. It replaces the in-memory workout cache, its stale
keys and the refresh policy's per-mode invalidation.

| Mode | Fetched | Kept as | Offline |
|---|---|---|---|
| Review (`learned`) | up to 50 due cards | lessons of 10 | each lesson once |
| New | 20 cards | lessons of 4 | each lesson once |
| Practice | a pool of 100 cards | one pool | a lesson is 20 cards drawn at random, without end |

- **Fetching.** One `/lessons/generate` with the pack's size as `max_n`; the concepts are cut
  into lessons of the mode's size, in the order returned; one `/lessons/generate-exercises`
  per lesson, one after another. The practice pool is cut the same way (5 requests of 20) and
  kept as one pool of card-and-exercise pairs. The exercises are kept as the API sent them;
  leaving out listening exercises when the device is silent happens when a lesson starts,
  not when it is fetched.
- **Starting a lesson** takes the first lesson of the pack, online and offline alike. A
  lesson online therefore starts without a request.
- **Using up.** A Review or New lesson leaves the pack at its first answer: from then on its
  answers are safe in the outbox, so an app closed half-way cannot offer the lesson again. A
  lesson left without an answer stays. Cards of it that were not answered come
  back with the next top-up, since the server still has them as due or new. Practice leaves
  the pool as it is.
- **Topping up**, only when connected, and only once `sendPending` has left nothing of this
  user in the outbox (otherwise the server would hand out the same cards again). A pack is
  fetched again when it has less than one lesson left, is more than a day old, or was fetched
  for another scope (language or filters changed). Pull-to-refresh fetches all three. The
  moments are the ones that refresh today (cold start, a lesson's end, saved lessons taken
  by the API, the timer for the first card falling due, a language or filter change,
  pull-to-refresh) plus the connection coming back.
- **One pack per mode** and language pair, for the filters in use. Changing filters offline leaves nothing to
  start until the connection is back; the filter sheet says so.
- **The hub offline.** A mode's card is enabled when its pack has a lesson. The counts and
  the bins chart show what was last loaded.
- **Audio.** When a pack is fetched, the clips of its cards are downloaded to disk, and
  playing reads the file when there is one. New cards without audio get it generated then,
  as the lesson prefetch does now.
- **Images** of the pack's cards are fetched into the existing disk cache at the same time.
  Its limits go up (my call: 1,000 files, 30 days) so a pack's images are not pushed out by
  browsing Cards.

### Course lessons: the cards kept on the device

- The board is kept as last loaded (one cache entry); the hub, the strip and the bins read
  it as now.
- After a board load, the bodies of the cards the next lessons need are fetched with
  `/course/review` by ids (30 a request) and kept: the next 20 new cards, up to 50 due cards
  and up to 100 practice cards, all read from the board as `CourseLessonCounts` does.
- A lesson is built on the device from kept cards, as now from fetched ones, online and
  offline alike. Online, cards not kept yet are fetched as now.
- A kept card carries the one question the server picked. To keep questions turning over,
  the cards a lesson asked are fetched again right after it when connected (one request), and
  all kept cards with the daily top-up. Offline, a card asks the same question until the next
  sync (my call; the picking rule stays on the server).
- After a lesson offline, the kept board is updated on the device just enough for the start
  card to be right: new cards learned are in the deck, reviewed cards are no longer due. The
  next board load replaces it.
- Practice draws from the kept practice cards without end.
- Example audio: clips that already exist are downloaded with the kept cards; one that was
  never made needs a connection (my call: making every example's clip ahead would be hundreds
  of text-to-speech requests per learner).
- The same top-up rule: only after the outbox is empty.

### Symbol lessons: the board kept on the device

- The board is kept as last loaded; lessons are built from it as now, so New, Review and
  Practice all work offline without a pack and without a limit of their own.
- After a lesson offline the kept board is updated on the device as the Course's is.
- When a board loads while connected: the clips of the symbols the next lessons ask (the
  next 20 new, up to 50 due, up to 100 in practice) are downloaded to disk, and the
  handwriting model of the script is fetched, so it is there before the first lesson offline.
- The Symbols cards screen reads the kept board. The Rules cards screen lists from the kept
  board and opens a card whose body is kept (my call).

### Cards: the whole list, read-only

This is the Cards tab of Words and of Phrases.

- When connected, the whole list of the language pair and subject is fetched in the
  background, at most once a day and after the learner changes a card, in the default order,
  and kept as one file. It is fetched again, never patched.
- The first-page cache stays as it is (my call): it keeps the page of the learner's saved
  filter and sort, so cold start online is as fast as now.
- Offline, the tab shows the kept whole list, whatever filter was saved, with text search over the card's words in both
  languages, done on the device. A card opens as now, with whatever of it was loaded
  (its grammar breakdown only if it was opened before, its image if it is on disk).
- Filters, sorting, edit, create, delete, export and AI actions are disabled offline with the
  "needs a connection" note. The Create tab shows the note in place of its form.

### Switching language offline (added with plan 3)

- The language pair is an account setting on the server. When the request that changes it
  cannot reach the server, the app switches on the device at once, remembers the change and
  sends it when the connection is back. The change made last wins: a change waiting on the
  device is sent before the account is read from the server again.
- While a change waits, New and Review do not start in any subject, with the "needs a
  connection" note: what the device has for that pair may be from long ago. Practice and
  Cards work with what is kept. Switching back offline to the pair the server has drops the
  waiting change, and New and Review work again.
- The list of languages is kept on the device, so the picker works offline.
- The API records a lesson in the language of its cards, so lessons done before or after an
  offline switch arrive right in any order.

### Order of work

Three plans, each shippable on its own, in this order:

1. Storage and word and phrase lessons (the pack, audio on disk, the hub offline, the note).
2. Course and Symbol lessons (both keep a board and update it after a lesson offline).
3. Cards, and switching language offline.

## Accepted limits

- A pack is a snapshot: cards that become due after it was fetched wait for the next top-up,
  at most a day when online.
- New cards are fixed up to 20 ahead; adding cards or changing topics shows after the next
  top-up or a pull-to-refresh.
- The same card reviewed on two devices before either syncs: both answers are stored, the bin
  moves once.
- The hub's numbers are a little behind after lessons done offline, until the next sync.

## Left to the builder

- The file layout and the pack's JSON shape.
- Whether the pack code is a store in `learn/data/` with the controller reading it, and how
  much of `learn_controller_workout_cache.dart` and `LearnWorkoutRefreshPolicy` remains; the
  aim is fewer moving parts than now.
- How the whole Cards list is fetched (page size, how many requests) and parsed off the main
  thread.
- The look and wording of the "Offline" note and the "needs a connection" notes, in all app
  languages.
- Where the hub's due count comes from once no `/lessons/generate` runs after a lesson
  online (the Leitner distribution, or counted on the device).
- A free user's New pack stops where the server stops it (premium packs, `generation.py`);
  the hub must still say why.
- Tests: a lesson starts and ends with requests failing; its results are sent later, once; a
  top-up waits for the outbox; a used lesson does not come back; Practice repeats; the
  online path makes no extra request at lesson start.
