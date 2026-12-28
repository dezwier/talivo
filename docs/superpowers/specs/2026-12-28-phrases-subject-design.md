# Phrases: sentences get their own subject

Project 1 of 2. Project 2 (phrase level decks: pack order, shop, prefab sentences per CEFR level,
levels for existing public sentences) gets its own design and builds on this one.

## Why

Word cards and sentence cards share the Words subject, told apart only by a words/sentences
filter. Sentences are buried there, and they cannot get their own level path while they live
inside Words. Splitting them gives each a clean home: the subject switch becomes
Symbols, Words, Phrases, Rules.

## What the learner sees

- **The switch** has four subjects, in this order: Symbols, Words, Phrases, Rules.
- **Phrases** has its own Cards, Learn and Create, which look and work like those of Words. Cards
  and Learn show sentence cards only; Words shows word cards only. The words/sentences filter is
  gone from both, since the switch replaces it.
- **Decks.** Every deck is a words deck or a sentences deck, and separately public or private.
  All four combinations exist. Each subject lists, browses and creates only its own decks. Who
  may make a deck public does not change (admins only, as now). The CEFR level decks stay
  admin-only.
- **Cards.** Every card is a word or a sentence. A card can be in several decks, all of its own
  kind.
- **Create.** A card created from Words is a word; one created from Phrases is a sentence. The
  deck chips show the subject's decks, and a deck made there is of that subject's kind.
  - While building the card the AI first judges whether the text is a word or a sentence, and
    the card is built once, in the format of that verdict (my call: no second generation, and no
    made-up part of speech for a sentence).
  - So a word created in Words is a full word card: the AI works out the part of speech, and the
    card gets gender, article and example sentence, like the level words. A sentence created in
    Phrases is built as sentence cards are today.
  - When the verdict disagrees with the subject, the app asks once, when generation of the batch
    has finished: "2 of these look like sentences. Move them to Phrases?" with the cards listed.
    Yes moves them, with no rebuild. No keeps them where they are, in the format of the verdict,
    and they are not asked about again.
  - A user-made word has no CEFR level (my call). In Words it shows under "no level".
- **Moving later.** A deck can be moved by its owner or an admin (in the deck's edit sheet); a
  card by its creator or an admin (in the card's edit screen). This is narrower than edit access
  (my call).
  - Moving only changes where the card lives: which subject shows it and which ranking it counts
    for. The card's content is never rebuilt. A move can be made back by hand; there is no
    undo that restores the decks a card left (my call).
  - Moving a deck moves all its cards. Cards that are also in other decks of the old kind leave
    those decks, also when those belong to someone else. Cards the person did not create (unless
    they are an admin), and cards in a level deck, are not moved: they leave the moved deck
    instead. A confirmation says how many cards move and how many leave which decks, before
    anything happens. Other owners and subscribers are not notified (my call).
  - Moving a single card takes it out of its decks (they are all of the old kind), after the same
    kind of confirmation.
  - Level decks and their cards cannot be moved in the app.
  - Learning progress (bin, due date, history) moves with the card.
- **Rankings and trophies** have four subjects. Words counts unique words in word cards, as now
  but without the sentence cards. Phrases counts cards, as Symbols and Rules do. Trophies
  already won stay as they are, under Words. The answer streak stays one streak across all
  subjects.

## Goals

- A card and a deck each carry their kind explicitly, set by the person, not derived.
- Words and Phrases share one implementation of Cards, Learn and Create, differing by kind.
- Old app versions in the field keep working against the new API.

## Non-goals

- Phrase level decks, pack order and shop for phrases, prefab sentences, levels for sentences
  (project 2). Until then Phrases holds people's own decks and today's public sentence decks, and
  a sentence has no level, as now.
- Letting non-admins make a deck public.
- Rebuilding a card's content when it is moved after creation.
- Recomputing or relabelling past trophies and rankings.
- Changes to the admin (learnfromdata `private/admin`), beyond not breaking it.

## Anti-goals (failure even if it works)

- A card made by a user lands in a level deck, in the pack order or in the shop. User-made word
  cards now have a part of speech, which today is the mark of a level word: every place that
  reads it that way must stop doing so.
- A move loses learning progress, or silently drops cards from a deck without the confirmation.
- Two copies of the Cards, Learn or Create screens that drift apart.
- Someone on an old app version loses sight of their sentence cards.

## Constraints

- **Kind and format are two things.** Format is what the card's content looks like: word format
  (part of speech, gender, article, example sentence) when `concept.word_type` holds a part of
  speech, sentence format (grammar breakdown) otherwise; `lemma.entry_kind` follows it per
  language. This stays as it is. Kind is new: where the card lives. Format follows the AI's
  verdict at creation and never changes after; kind follows the person. They differ after a
  move, or when someone keeps a card against the AI's advice.
- **"Words deck" no longer means "level deck".** Today `Topic.word_type == WORDS` is used as
  "this is a CEFR level pack" because only admins could make one. Each of these must be checked
  and, where it means level pack, made to say so: `services/pack_access.py`,
  `services/concept_service/pack_order.py`, `cefr_topics.py`, `topic_links.py`
  (`check_words_pack_holds_words`), `pack_twins.py`, `services/shop/catalog.py`,
  `services/filter_service/queries.py`, `services/topic_service/read_queries.py` (pack ordering
  of public words decks). `align_concept_cefr_and_topics` puts a card with a part of speech and a
  level into a level pack: a user-made card must never take that path.
- **Deck creation** always sets a sentences deck today (`topic_service/write.py`); it must take
  the kind from the request, defaulting to sentences for old apps.
- **Old apps.** They send `subject=words` and an optional `card_kinds`. For them: no `card_kinds`
  still returns both kinds; `card_kinds=words|sentences` now reads the stored kind; rankings for
  `words` show the new, narrower Words count; a trophy with subject `phrases` falls back to Words
  on old apps (`StudyMode.fromSubject`), which is fine.
- **App.** `StudyMode` gains a value for Phrases; existing names are stored on devices and must
  not be renamed. API subject string: `phrases`. New strings go in every UI locale
  (`docs/ADD_UI_LOCALE.md`). Naming and layering per `AGENTS.md`.
- **AI.** The lemma prompt and its validation (`api/app/llm_config`, `lemma_service`) today get
  the part of speech from the concept and never classify. New: for a user-made card, the model
  returns its word-or-sentence verdict and, for a word, picks the part of speech from the
  language's allowed list (`language_pos.yaml`). It never sets `concept.cefr` on a user-made
  card. Level-word generation must not change. Follow the llm_config
  README: compare rendered prompts offline and add regression cases before any paid run.

## Approaches

1. **An explicit kind on deck and card, separate from format (chosen).** Decks already have it
   (`topic.word_type`); cards get a new field. Moves are a field update.
2. **Derive a card's kind from its decks.** Rejected: cards in no deck have no kind, and a kind
   could not be set per card.
3. **Reuse the format marker (`lemma.entry_kind` / `concept.word_type`) as the kind.** Rejected:
   it is per language and drives the card's content, so a move would rebuild the card, which
   Désiré ruled out.

Désiré chose: kind is only where the card lives; decks of one kind only; public/private
independent of kind; user-made cards in Words are full word cards; the AI only advises, the
person decides.

## Existing data

- Decks keep the kind they have. In practice: level decks and other admin words decks are words,
  everything users made is sentences.
- A card takes its kind from its decks: in a words deck, a word; otherwise in a sentences deck, a
  sentence; in no deck, a word if it has word format, else a sentence.
- A card that is in both a words deck and a sentences deck (a level word someone also put in
  their own deck) breaks the one-kind rule. The migration first reports how many there are, per
  deck, without changing anything. If there are none, it proceeds. If there are some, stop and
  ask Désiré what to do with them before migrating.
- Existing word-format cards in private decks become sentences with their deck and keep their
  word content. Their owner can move them.

## Left to the builder

- Field and enum names, and whether to rename `topic.word_type` (it is easy to confuse with
  `concept.word_type`, the part of speech).
- How a level deck is marked as such.
- How the AI's verdict and the "don't ask again" answer are stored, and the endpoint shapes for
  moving a deck or card and for the confirmation counts.
- How Cards, Learn and Create are parameterised by kind, and how per-subject filter settings are
  kept on the device (today's Words settings should carry over to Words).
- Which filters Phrases shows: no part-of-speech and no level filters until project 2.
- How the profile's per-language stats show Phrases (my call: its own line, like Symbols and
  Rules).
- Order of release: API and migration first, compatible with old apps, then the app.
- Tests: backend for the migration rule, moves, creation in each subject, level-pack guards and
  old-app parameters; Flutter for the switch, the filtered screens and the move confirmations.
