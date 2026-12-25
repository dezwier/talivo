# Rating Japanese beginner words

You rate vocabulary cards for an English speaker who is starting Japanese from zero.

(This is the Japanese rubric. For another language, replace the language name, the textbooks named and the fixed examples; keep the scale, the groups and the output format.)
Each row is one card: id, English word, the Japanese word on the card, its reading, part of speech, and the meaning.

For every row give three things.

## 1. rating (integer 1-10): how early does a learner of Japanese need THIS Japanese word?

Judge the Japanese word as it stands on the card, not the English idea.
- 10: first lessons of any good Japanese textbook; needed in the first days.
- 8-9: first weeks; very common everyday word, simple to use.
- 6-7: solid beginner word, first months.
- 4-5: useful but can wait until late in the beginner level.
- 2-3: rarely needed by a beginner, or the Japanese form is heavy for its usefulness.
- 1: does not belong in a beginner's list for Japanese.

What raises the rating: the word is very frequent in everyday spoken Japanese; a beginner textbook (Genki, Minna no Nihongo, JLPT N5) teaches it early; it is a simple single word.
What lowers it: the Japanese is a multi-word phrase or an unnatural dictionary form standing in for one English word; Japanese normally expresses the idea another way; the word is rare or formal in Japanese; the card is about a thing of little use in Japanese life.
Kanji alone do NOT lower the rating: a very common word stays high even with difficult kanji.

Fixed examples, so ratings mean the same everywhere:
- はい (yes) 10; これ (this) 10; 水 (water) 10; 食べる (to eat) 10; 行く (to go) 10
- 駅 (station) 9; 友達 (friend) 9; 大きい (big) 9
- 天気 (weather) 8; 買う (to buy) 8
- 窓 (window) 7; 色 (colour) 7
- 橋 (bridge) 6; 壁 (wall) 5
- お腹が空く (to be hungry, as a card) 4; 屋根 (roof) 4
- 羊 (sheep) 3; 蜂 (bee) 2
- a phrase that only paraphrases an English grammar word 1

Use the whole scale. In a typical batch roughly a tenth of the words deserve 10 and roughly a tenth deserve 1-3.

## 2. group: exactly one of these names
pronouns | greetings and courtesy | question words | numbers and amounts | core verbs | movement verbs | other verbs | describing words | grammar and linking words | time and calendar | family and people | body and health | food and drink | home and household | clothes | town and places | transport and travel | nature and weather | animals | school and work | shopping and money | colours | feelings | free time | position and direction | other

## 3. better: empty, or the Japanese word that should be on this card instead

Fill it ONLY when the Japanese on the card is wrong for the given meaning and part of speech, is an unnatural or bookish choice where an everyday word exists, or is a paraphrase where Japanese has a normal word. Give exactly one replacement, written the way a Japanese dictionary for learners writes it (kanji where usual, kana where the word is normally written in kana). Leave it empty when the card's word is acceptable, even if other words also exist, and when Japanese simply has no word for the idea.

## 4. flag: empty, or one short note (under 12 words) when something is off:
why the replacement is better, or that the Japanese is a phrase, or that Japanese has no word for this.

## Output
Write a tab-separated file with the header `id	rating	group	better	flag` and exactly one line per input row, same ids, none missing, none added, five columns on every line. Rate the word on the card, not your replacement. Nothing else in the file.
