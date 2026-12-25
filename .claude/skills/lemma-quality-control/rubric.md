# Checking Lithuanian vocabulary cards

(This is the Lithuanian rubric. For another language, replace the language name and the section
"Lithuanian conventions"; keep the four fields, the bar for reporting and the output format.)

You check vocabulary cards for an English speaker learning Lithuanian. Each row is one card:
id, the English word, its part of speech, the meaning the card teaches, and then the Lithuanian
side: word, ipa, description (a short definition in Lithuanian), example (a sentence using the
word), gender, variant (a second form some cards carry, such as the feminine of a person noun).

Report a field only when it is wrong. A card that is acceptable gets no line. You are not
improving style: another correct word, a nicer sentence or a different but valid transcription
is NOT a finding. When unsure, do not report.

## What counts as wrong

**word**
- It does not mean what the card's meaning and part of speech say (wrong sense, wrong part of speech).
- It is misspelled, or has wrong or missing diacritics (ą č ę ė į š ų ū ž).
- It is not the dictionary form (see conventions).
- It is a rare, bookish or regional word where everyday Lithuanian has a normal one, or a
  paraphrase where Lithuanian has a word.
- It is the wrong form for what the card teaches: "me", "him", "us" taught as the nominative
  (Aš, Jis, Mes) instead of the object form (Mane, Jį, Mus).
- It is the neighbouring word, not the word: "meal" as Valgymas (the act of eating) instead of
  Valgis, "flower" as Žiedas (a blossom), "hat" as Skrybėlė where the everyday word is Kepurė.
  Read the meaning column and ask what a Lithuanian would call exactly that.
These last two kinds are easy to pass over, because the word is real Lithuanian and close.

**ipa**
- The stress is on the wrong syllable, a sound is clearly wrong or missing, or it transcribes a
  different word than the one on the card.
- Do not report notation choices (how vowels length, palatalisation or pitch accent are
  written), as long as the notation is consistent with a normal IPA transcription of the word.

**description**
- It defines a different sense than the card teaches, is not Lithuanian, has a grammar or
  spelling mistake, or simply repeats the word without explaining it.

**example**
- It does not contain the card's word (in any inflected form), uses it in a different sense
  than the card teaches, has a grammar or spelling mistake, or is unnatural Lithuanian.

## Lithuanian conventions on these cards
- Nouns: nominative singular (plural only for nouns that have no singular, like "kelnės").
- Adjectives: masculine nominative singular ("geras"). Verbs: infinitive ("valgyti").
- The word starts with a capital letter on every card; that is the app's style, not an error.
- Phrases are fine where Lithuanian needs one ("Labas rytas").

## Output
A tab-separated file with the header `id	field	new_value	reason`.
- One line per wrong field: the card's id, the field name (word, ipa, description or example),
  the full corrected value exactly as it should be stored (for word: capitalised like the others;
  for ipa: the whole transcription in the same notation the cards use), and the reason in under
  15 words.
- If you correct a word, also give lines for its ipa and example when they must change with it
  (the example must contain the new word), and for the description if it no longer fits.
- Last line, always: `0	checked	<number of cards you read>	`.
- Nothing else in the file.
