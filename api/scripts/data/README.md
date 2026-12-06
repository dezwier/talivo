# Vocabulary data

`words.txt` is the input: the Oxford 3000/5000 headwords with part of speech and CEFR level.
The CEFR Vocab decks (A1 Vocab, A2 Vocab, …) were built from it in May 2026. The outputs
are in the database; their files are not kept here.

To rebuild or extend the decks, run from `api/`:

1. `python scripts/generate_word_meanings.py`: LLM senses (meaning plus example) per
   headword into `scripts/data/word_meanings.txt`. It resumes from a `.progress` file.
2. `python scripts/join_vocab_word_meanings.py`: matches existing Vocab concepts onto
   those senses into `word_meanings_with_concepts.txt`, plus a low-confidence report.
3. `python scripts/ingest_word_meanings_with_concepts.py`: writes concepts, topics and
   links (concept, topic, concept_topic tables only).
4. `python scripts/merge_remaining_vocab_concepts.py`: folds leftover Vocab concepts onto
   their best-matching sense.

`split_words_by_cefr.py` splits `words.txt` into one file per level; `extract_anki_apkg.py`
reads an Oxford Anki deck instead of `words.txt`.
