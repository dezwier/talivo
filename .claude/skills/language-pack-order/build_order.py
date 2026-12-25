"""Build a language's order of a level from the ratings.

    python build_order.py <work> <language> <band>

Reads <work>/rated.json (cards.py combine), <work>/corrections.csv (optional: the words you
correct, with a ``score`` for the corrected word) and <work>/judgments.json (optional):

    {"second_meanings": [card ids], "different_words": [card ids], "sets": {...}}

- second_meanings: a card whose word repeats an earlier card's word but teaches another meaning
  (高い "high" after 高い "expensive"). It is placed right after that card.
- different_words: a card whose written word equals another's by accident (空 sky / 空 empty).
  It is placed on its own score.
- Every other repeat of a word (the same meaning again) goes to the end of the level.

Writes <work>/<language>_<band>.csv, the file for api/app/data/pack_orders/, and prints the checks.

Method: the two ratings are averaged. Fixed sets (numbers, weekdays, months, ...) stay whole.
Per topic, cards are cut into blocks of about 10 by score. Blocks are ranked by the mean of
their five strongest words and packed 100 places at a time; a set is never split over two
packs. Inside a pack the blocks follow a fixed topic sequence.
"""
import collections
import csv
import json
import os
import statistics
import sys

PACK = 100
BLOCK = 10
TOPICS = ("greetings and courtesy|pronouns|verbs|question words|grammar and linking words|numbers and amounts|"
          "family and people|food and drink|describing words|position and direction|time and calendar|"
          "home and household|school and work|town and places|transport and travel|shopping and money|"
          "body and health|clothes|colours|nature and weather|animals|free time|other").split("|")
MERGE = {"core verbs": "verbs", "movement verbs": "verbs", "other verbs": "verbs", "feelings": "describing words"}
# name: (English words, part of speech or None, topic). The first card with that English word counts.
SETS = {
    "numbers 1-10": ("One Two Three Four Five Six Seven Eight Nine Ten", "number", "numbers and amounts"),
    "numbers 11-19": ("Eleven Twelve Thirteen Fourteen Fifteen Sixteen Seventeen Eighteen Nineteen", None, "numbers and amounts"),
    "tens": ("Twenty Thirty Forty Fifty Sixty Seventy Eighty Ninety", None, "numbers and amounts"),
    "ordinals": ("Second Third Fourth Fifth Sixth", "number", "numbers and amounts"),
    "weekdays": ("Monday Tuesday Wednesday Thursday Friday Saturday Sunday", None, "time and calendar"),
    "months": ("January February March April May June July August September October November December", None, "time and calendar"),
    "seasons": ("Spring Summer Autumn Winter", "noun", "time and calendar"),
    "compass": ("North East South West", "noun", "position and direction"),
}
MUST_HAVE = ("Yes No I You Water Eat Drink Go Come What Where Who This Thanks Hello Sorry Good Big Small One Ten "
             "Today Now Person Name Do Be Want Like Not Please").split()


def main(work, language, band):
    rows = json.load(open(f"{work}/rated.json"))
    judgments = json.load(open(f"{work}/judgments.json")) if os.path.exists(f"{work}/judgments.json") else {}
    second_meanings = set(judgments.get("second_meanings", []))
    different_words = set(judgments.get("different_words", []))
    sets = {**SETS, **{k: tuple(v) for k, v in judgments.get("sets", {}).items()}}
    for row in rows:
        row["old_word"] = row["word"]
        row["reading"] = row["scripts"].get("latin_translit", "")
        row["group"] = MERGE.get(row["g1"], row["g1"])
    if os.path.exists(f"{work}/corrections.csv"):
        by_id = {row["id"]: row for row in rows}
        for fix in csv.DictReader(open(f"{work}/corrections.csv", encoding="utf-8")):
            row = by_id[int(fix["concept_id"])]
            assert row["word"] == fix["old_text"], f"card {row['id']} shows {row['word']}, not {fix['old_text']}"
            row.update(word=fix["text"], reading=fix.get("latin_translit") or row["reading"],
                       score=float(fix["score"]), fixed=True)

    in_set = {}
    members = {}
    for name, (words, pos, topic) in sets.items():
        found = []
        for word in words.split():
            match = [r for r in rows if r["en"] == word and (pos is None or r["pos"] == pos)]
            if match:
                found.append(min(match, key=lambda r: r["n"]))
        if not found:
            continue
        score = statistics.mean(r["score"] for r in found)
        for r in found:
            in_set[r["id"]] = name
            r["group"], r["set_score"] = topic, score
        members[name] = (found, topic, score)

    by_word = collections.defaultdict(list)
    for row in rows:
        by_word[row["word"]].append(row)
    tail, follow = [], collections.defaultdict(list)
    for same in by_word.values():
        if len(same) < 2:
            continue
        same.sort(key=lambda r: (r["id"] not in in_set, -r["score"], r["n"]))
        first = same[0]
        for row in same[1:]:
            if row["id"] in in_set or row["id"] in different_words:
                continue
            if row["id"] in second_meanings and first["id"] in in_set:
                continue  # a set stays whole: the second meaning is placed on its own score
            if row["id"] in second_meanings:
                follow[first["id"]].append(row)
                row["note"] = "second meaning of " + first["en"]
            else:
                tail.append(row)
                row["note"] = "repeat of " + first["en"]
    moved = {r["id"] for r in tail} | {r["id"] for rs in follow.values() for r in rs}

    units = [[r] + sorted(follow.get(r["id"], []), key=lambda x: -x["score"])
             for r in rows if r["id"] not in moved and r["id"] not in in_set]
    blocks = []
    for topic in TOPICS:
        cut, current = [], []
        for unit in sorted((u for u in units if u[0]["group"] == topic), key=lambda u: (-u[0]["score"], u[0]["n"])):
            current += unit
            if len(current) >= BLOCK:
                cut.append(current)
                current = []
        if current:
            if len(current) < BLOCK // 2 and cut:
                cut[-1] += current
            else:
                cut.append(current)
        for index, cards in enumerate(cut):
            top = sorted((c["score"] for c in cards), reverse=True)[:5]
            blocks.append({"name": f"{topic} {index + 1}", "group": topic, "cards": cards, "score": statistics.mean(top)})
    unknown = sorted({u[0]["group"] for u in units} - set(TOPICS))
    assert not unknown, f"groups outside the topic list: {unknown}"
    for name, (found, topic, score) in members.items():
        blocks.append({"name": name, "group": topic, "cards": found, "score": score})
    blocks.sort(key=lambda b: (-b["score"], min(c["n"] for c in b["cards"])))

    packs, waiting = [[]], blocks[:]
    filled = lambda pack: sum(len(b["cards"]) for b in pack)  # noqa: E731
    while waiting:
        room = PACK - filled(packs[-1])
        fits = next((i for i, b in enumerate(waiting[:8]) if len(b["cards"]) <= room), None)
        if fits is None:
            # Nothing near the top fits: fill the pack from the first block that is not a set.
            split = next((i for i, b in enumerate(waiting[:8]) if b["name"] not in sets), None)
            if room > 0 and split is not None:
                block = waiting[split]
                packs[-1].append({**block, "cards": block["cards"][:room]})
                block["cards"] = block["cards"][room:]
            if filled(packs[-1]) == PACK or split is None:
                packs.append([])
            continue
        packs[-1].append(waiting.pop(fits))
        if filled(packs[-1]) == PACK and waiting:
            packs.append([])

    order = []
    for pack in packs:
        pack.sort(key=lambda b: (TOPICS.index(b["group"]), -b["score"]))
        for block in pack:
            for card in block["cards"]:
                card["block"] = block["name"]
                order.append(card)
    tail.sort(key=lambda r: (-r["score"], r["n"]))
    for row in tail:
        row["block"] = "repeats"
    order += tail
    assert len(order) == len(rows) and len({r["id"] for r in order}) == len(rows)

    path = f"{work}/{language}_{band}.csv"
    with open(path, "w", newline="", encoding="utf-8") as handle:
        writer = csv.writer(handle)
        writer.writerow(["concept_id", "place", "japanese" if language == "jp" else "word", "reading", "english",
                         "score_1", "score_2", "score", "block", "note", "corrected_from"])
        for place, r in enumerate(order, start=1):
            r["place"] = place
            writer.writerow([r["id"], place, r["word"], r["reading"], r["en"], r["r1"], r["r2"], r["score"],
                             r["block"], r.get("note", ""), r["old_word"] if r.get("fixed") else ""])

    pack_of = lambda r: (r["place"] - 1) // PACK + 1  # noqa: E731
    print(f"{path}: {len(order)} cards, {len(blocks)} blocks, {len(tail)} repeats at the end, "
          f"{len(moved) - len(tail)} second meanings")
    late = [w for w in MUST_HAVE if min((r["place"] for r in order if r["en"] == w), default=0) > 2 * PACK]
    print("must-have words after place 200:", late or "none")
    print("sets over more than one pack:", [n for n, (found, _, _) in members.items() if len({pack_of(r) for r in found}) > 1] or "none")
    first = collections.Counter(r["word"] for r in order[:2 * PACK])
    print("words twice in the first 200 (should all be second meanings):", [w for w, n in first.items() if n > 1])
    print("cards moving 3 packs or more:", sum(1 for r in order if abs(r["pack"] - pack_of(r)) >= 3))


if __name__ == "__main__":
    main(*sys.argv[1:4])
