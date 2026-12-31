# Talivo script quality

How each script is taught as symbol cards (the app's Symbols mode), next to
[llm_config](../llm_config/README.md), which does the same for generated words and rules.
Review [scripts.yaml](scripts.yaml) whenever a handwriting model, a speech voice or a language
model changes, when a script or language is added, and when learners report a symbol that is
judged or spoken wrongly. The API reads the YAML when it starts.

| Field | What it decides |
| --- | --- |
| `status` | `live`: decks ship. `planned`: it fits, not written. `no`: its symbols are words (kanji, Han), taught on word cards. A deck file is refused unless its script is `live`. |
| `size` | About how many symbols a learner meets: how long the deck takes. |
| `languages` | Which languages use the script, and the handwriting model that reads each (a Google ML Kit Digital Ink tag). `null`: no model, the learner judges their own drawing. `GET /symbols` gives it to the app as `handwriting_model`. |
| `decisions` | How its cards are made: what one card is, what is drawn, what is spoken, how languages share decks. New decks of the script follow them. |
| `revisit` | What is knowingly weak or left out, to take up when the tools allow. |

The decks themselves are JSON files in
[symbol_service/content](../services/symbol_service/content), one per language and deck,
validated when they load ([content.py](../services/symbol_service/content.py)). They were
written by hand with a language model and are not generated at run time: no API call makes or
changes a symbol.

## One card for the same symbol in two languages

A learner's card is kept by what the symbol is: its script, deck, character and sound
(`symbol_service.content.shared_key`). Russian а is Bulgarian а, so learning it once counts in
both; г is another card in Ukrainian, where it is said h. Give a symbol the same deck name,
character and romanization as its twin in another language to share it, and a different
romanization to keep it apart. Changing a symbol's romanization starts it over for learners.

## Romanization

[romanization.yaml](romanization.yaml) names the one way each language is written in Latin
letters (`latin_translit`). The word prompt quotes the language's line. A language listed under
`computed` (Amharic, Japanese, Korean, the Cyrillic languages, Greek) is respelled by code from its own script when a word is saved
([utils/romanize](../utils/romanize/)), so every card of the language reads the same; the model is
not asked for a standard there, so the prompt of those languages does not change.
Changing a line changes the prompt version of that language's cards: they show as Outdated in
the admin until regenerated.

## Readings on rule cards

A learner of a new script cannot read a rule card's examples and answers yet. So a theory card of
such a pair comes with readings: each of its texts in the learned language in Latin letters, by
the same standard as the words ([readings.py](../services/course_service/readings.py)). The app
shows them under the text while its reading help is on: by default at A1 only, and the learner
can switch it on or off for every level.

- A pair has readings when the learned language has a line in `romanization.yaml` and the
  learner's own language is not written in the same script (Ukrainian to Russian has none).
- Hangul, Cyrillic and Greek give their reading: it is computed when a card is shown, never
  stored and never asked of the model, so every card of those languages has it today.
- Every other script is asked of the model (the `readings` block of
  [theory_cards.yaml](../llm_config/theory_cards.yaml), with the language's standard). Japanese
  and Ge'ez are then respelled from the script, the model's reading saying only where words end
  and which は is "wa".
- A Japanese card made before readings shows a computed guess (a は or へ that ends a word is the
  particle; words are where the text has spaces) until it is made again. Cards of the other asked
  scripts (Arabic, Hebrew, Chinese, Thai, the Indian scripts) have none until then. Both show as
  Outdated under Prompt version in the admin.

## What a better model would change

Each entry's `revisit` is specific. Across scripts the same four limits return:

1. **Drawing is judged by a recognizer of characters, not of strokes.** ML Kit says which
   character a drawing looks like. It does not see stroke order or direction, so neither is
   taught, and look-alikes are accepted (`accept` on a symbol). A model that scores strokes
   would allow stroke order, and would tell シ from ツ.
2. **Languages without a model fall back on the learner's own judgement** (`languages: null`:
   Ancient Greek, Biblical Hebrew, Pashto). Check the
   [model list](https://developers.google.com/ml-kit/vision/digital-ink-recognition/base-models)
   when ML Kit updates, and try the nearest model (modern Greek for ancient) before giving up.
3. **A symbol is spoken by text-to-speech from `say`** (a letter's name, a consonant in a
   syllable) or from the symbol itself. Voices read single characters unevenly. Listen to a deck
   after changing voices; fix a bad one with `say`. Clips are stored: a changed `say` makes a
   new clip, the old one stays until removed.
4. **Example words and their romanization were written once.** A meaning shows only when the
   word is also a word card of the language (looked up by its text). Regenerate examples from
   the language's own A1 words when the word lists are complete, so every example has a meaning.

## Adding a script or a language

1. Set the script's entry to `live`, list its languages with their model tags, and write its
   `decisions` first: they are the brief for the decks.
2. Write `content/<language>_<deck>.json`. One file per language, in that language's own order
   and with its own example words; `also_for` only where the deck is truly the same (the spoken
   varieties of Arabic).
3. `pytest tests/symbols` from `api/`: every file loads, keys are unique in a language, and the
   shown sounds of a deck differ (a match exercise needs to tell them apart).
4. Nothing else: the app shows Symbols for a language as soon as it has a deck.
