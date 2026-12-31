# Talivo generation quality

Review these files whenever a model, language, script, POS or recurring error changes.
The API and workers read the YAML when they start. A deployment affects future calls.
Existing cards, saved versions and audio stay as they are until refreshed.

| Source | Quality decisions to revisit |
| --- | --- |
| [lemmas.yaml](lemmas.yaml) | Canonical dictionary form, sense, register, IPA and examples. Sentences have separate instructions. |
| [language_pos.yaml](language_pos.yaml) | Headword conventions, ordered forms, allowed values and related forms for the front or breakdown. |
| [languages.yaml](languages.yaml) | Language names and variety boundaries for lemmas and breakdowns. Theory uses the database language names. |
| [breakdowns.yaml](breakdowns.yaml) | Evidence for usage notes, explanation language, exact sentence coverage and single vs batch output. |
| [theory_catalog.yaml](theory_catalog.yaml) | CEFR progression, prerequisites, contrast with the learner's language, topic overlap, repetition and filling gaps. |
| [theory_cards.yaml](theory_cards.yaml) | Rules, examples, tables, vocabulary, questions, distractors, answer keys, batch and retry instructions; `readings` (each text in Latin letters) for a script the learner may not read yet. |
| [classify.yaml](classify.yaml) | What counts as a word and what as a sentence for a card a user makes, and its part of speech. |
| [lemma_repairs.yaml](lemma_repairs.yaml) | Standalone pronunciation and grammatical description requests. |
| [images.yaml](images.yaml) | Concept image instructions. Check visual sense, ambiguity and legibility at card size. |

## Word or sentence

A card made in the app has no part of speech. Before its first lemma,
[classification.py](../services/lemma_service/classification.py) asks once, for all its languages,
whether it is a word (and which part of speech) or a sentence. A word then gets the lemma prompt a
level word gets; the lemma prompts themselves do not know about this step. When the verdict is not
the kind the user made the card as, the app asks whether to move it. An unusable answer makes a
sentence and is not asked again; when the provider fails, the card's next generation job asks again. Level words, and cards whose part of speech an admin set, are never classified.

## How to change a rule

Edit the YAML here. Keep field names, JSON assembly, limits, validation and storage in
the services. Use [the language guide](../../../docs/ADD_LANGUAGE.md) for a new variety.
Quote YAML keys such as `"no"` and `"on"`. An anchor such as `&en_noun` is shared with every
`*en_noun` reference. Replace a reference with a local mapping to change just one language.
Explicit POS entries override defaults. Only the relevant rules for a word batch's
source POS hints are sent. The validator uses the actual target POS. Other languages
still receive the general dictionary instructions. Sentence prompts skip the registry.

## Review cycle

1. Start with a reported failure or an example from the
   [A1.1 comparison](../../../docs/a11-model-comparison.md). Check the English sense,
   POS, definition, example, script and variety first. A bad source affects every translation.
2. Render both paths offline. Try a polysemous word, an inflected form, a multiword
   expression, negation, a script without spaces, and a language without POS rules.
   Check for conflicting instructions, leaked languages, extra tokens and unresolved fields.
   For theory, inspect a full level, a top-up, a batch and a retry. Validate the sample.
3. Add a regression test. From the repo root run `make api-test` with the API environment
   active. For a quick pass from `api/`, run
   `pytest tests/test_llm_config.py tests/test_card_classification.py tests/test_word_details.py tests/test_grammar_breakdown_prompt.py tests/test_lemma_generation_batch.py tests/course/test_theory_catalog.py tests/course/test_card_generate.py`.
4. Before a large refresh, compare a small fixed sample blind across old and new outputs.
   Record the commit, model, input mix, actual cost including retries, rejected items
   and serious errors by language and POS. Prioritize disagreements and review some
   agreements too. Parsing and agreement alone cannot establish linguistic correctness.
5. Refresh dependent content selectively. A new headword can invalidate IPA, examples,
   breakdowns and speech. Changed catalog scope can invalidate theory questions and audio.
   Review curated overrides separately. Speech voices and locales are configured in
   [audio_service.py](../services/audio_service.py). Recheck them when voices change.

## Automatic prompt versions

[versions.py](versions.py) stores a short SHA-256 fingerprint and its scope alongside each
model's lemma and breakdown. Theory stores separate versions for the catalog entry and
card content. The card version also covers its generated questions. No manual version
bump or extra model call is needed. Restart the API and workers together after editing YAML.

- Lemmas use the configured variety, source POS, relevant form schema and word or
  sentence instructions. A batch includes its response format. Unrelated POS hints
  from other items in the batch do not affect a card's version.
- Breakdowns use the language pair, word or sentence instructions, applicable variant
  note and response format. Catalogs include initial and top-up instructions per level.
  Theory cards distinguish single, batch and retry instructions, including the sample; a pair
  whose readings the model writes (see [script_config](../script_config/README.md)) also has its
  learned language in the version, so its cards made without readings show as Outdated.
- The word or sentence question has its own fingerprint (`classify_version`). It is not stored
  with a card, and changing `classify.yaml` leaves every lemma's version as it is.
- The fingerprint tracks instructions. Model selection, source content, database
  metadata changes, generated text, and unrelated YAML comments are outside its scope.
  It cannot detect a bad translation or reconstruct the original request.
- In LearnFromData use **Prompt version** under Cards or Theory. **Outdated** means
  the saved fingerprint differs. **Untracked** means the version was never recorded.
  Missing work is separate. Migration 226 leaves historical values empty.
- With either filter, Generate can refresh matching work by the same model. Refreshing
  a lemma removes that version's breakdowns. Refill them afterwards using Missing.
  Catalogs match if any level differs. A prompt refresh creates an entire new catalog
  and preserves the previous generation for pinned learners. Filtered theory card
  runs cover the latest generation. Scheduled jobs keep their existing selection rules.

The dictionary editor uses `lemma_repairs.yaml` after a manual edit to request just IPA
or a grammatical description. These calls do not produce a complete AI lemma version.
