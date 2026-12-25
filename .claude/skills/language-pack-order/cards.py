"""Read a level's cards for one language from the Talivo API, and prepare and combine ratings.

    python cards.py fetch  <work> <language> <band>           # -> <work>/cards.json
    python cards.py correct <work> <corrections.csv>           # cards.json as it will be once the
                                                               # quality-control corrections are live
    python cards.py batch  <work> [--size 145] [--seeds 11 29] # -> <work>/batch_r<round>_<n>.tsv
    python cards.py combine <work>                             # out_r*_*.tsv -> <work>/rated.json

Needs API_CLIENT_SECRET in the environment (never print it) and TALIVO_HOST, e.g.
https://archipelago-production.up.railway.app. Without a login the API answers with the
shared pack order, which is what the ordering starts from.
"""
import csv
import glob
import json
import os
import random
import re
import sys
import urllib.request

PACK_OWNER = 7  # the "talivo" user: the packs' creator, whose id lets anyone preview them


def _call(path, body=None):
    request = urllib.request.Request(
        os.environ["TALIVO_HOST"].rstrip("/") + path,
        data=json.dumps(body).encode() if body is not None else None,
        headers={"content-type": "application/json", "X-API-Key": os.environ["API_CLIENT_SECRET"]},
    )
    return json.load(urllib.request.urlopen(request, timeout=60))


def fetch(work, language, band):
    topics = _call("/api/v1/topics")
    topics = topics if isinstance(topics, list) else topics.get("topics", topics.get("items", []))
    packs = {}
    for topic in topics:
        match = re.match(rf"^{band}\.(\d+) Vocab$", topic.get("name") or "")
        if match:
            packs[int(match.group(1))] = topic["id"]
    cards = []
    for number in sorted(packs):
        page = 1
        while True:
            answer = _call("/api/v1/dictionary", {
                "filter_config": {"user_id": PACK_OWNER, "visible_languages": f"en,{language}",
                                  "topic_ids": str(packs[number]), "include_without_topic": False},
                "page": page, "page_size": 100, "sort_by": "pack"})
            for item in answer["items"]:
                lemmas = {}
                for lemma in item["lemmas"]:
                    lemmas.setdefault(lemma["language_code"], []).append(lemma)
                english = (lemmas.get("en") or [{}])[0]
                own = lemmas.get(language) or []
                word = own[0] if own else {}
                cards.append({
                    "n": len(cards) + 1, "id": item["concept_id"], "pack": number,
                    "en": english.get("translation"), "desc": english.get("description"),
                    "pos": (english.get("lemma_word") or {}).get("pos"),
                    "word": word.get("translation"), "lemma_id": word.get("id"), "lemmas": len(own),
                    "scripts": {s["script_code"]: s["text"] for s in word.get("script_texts") or []},
                    "ipa": word.get("ipa"), "description": word.get("description"),
                    "example": (word.get("lemma_word") or {}).get("example_sentence"),
                    "gender": (word.get("lemma_word") or {}).get("gender"),
                    "article": (word.get("lemma_word") or {}).get("article"),
                    "variant": (word.get("lemma_word") or {}).get("variant_text"),
                })
            if not answer.get("has_next"):
                break
            page += 1
    json.dump(cards, open(f"{work}/cards.json", "w"), ensure_ascii=False, indent=1)
    missing = [c["id"] for c in cards if not c["word"]]
    print(f"{len(cards)} cards in {len(packs)} packs; without a {language} word: {len(missing)}; "
          f"with more than one: {sum(1 for c in cards if c['lemmas'] > 1)}")


def correct(work, corrections):
    """Apply a lemma-quality-control corrections file to cards.json, so the words are rated as
    learners will see them, before that file is live."""
    cards = json.load(open(f"{work}/cards.json"))
    by_id = {c["id"]: c for c in cards}
    words = 0
    for fix in csv.DictReader(open(corrections, encoding="utf-8")):
        card = by_id[int(fix["concept_id"])]
        new = (fix.get("text") or "").strip()
        if new and new != card["word"]:
            assert card["word"] == fix["old_text"], (card["id"], card["word"], fix["old_text"])
            card["word"], words = new, words + 1
            for code in card["scripts"]:
                if (fix.get(code) or "").strip():
                    card["scripts"][code] = fix[code].strip()
        for key, column in (("ipa", "ipa"), ("description", "description"), ("example", "example_sentence")):
            if (fix.get(column) or "").strip():
                card[key] = fix[column].strip()
    json.dump(cards, open(f"{work}/cards.json", "w"), ensure_ascii=False, indent=1)
    print(f"cards.json corrected; {words} cards have a new word")


def batch(work, size=145, seeds=(11, 29)):
    cards = [c for c in json.load(open(f"{work}/cards.json")) if c["word"]]
    for round_number, seed in enumerate(seeds, start=1):
        mixed = cards[:]
        random.Random(seed).shuffle(mixed)  # a different mix each round, so no rater sees a pack
        for index in range(0, len(mixed), size):
            with open(f"{work}/batch_r{round_number}_{index // size + 1}.tsv", "w", newline="") as handle:
                writer = csv.writer(handle, delimiter="\t")
                writer.writerow(["id", "english", "word", "reading", "part_of_speech", "meaning"])
                for c in mixed[index:index + size]:
                    reading = c["scripts"].get("latin_translit", "")
                    writer.writerow([c["id"], c["en"], c["word"], reading, c["pos"], c["desc"]])
    print("batches written; give each to its own rater with rubric.md, answers as out_r<round>_<n>.tsv")


def combine(work):
    cards = json.load(open(f"{work}/cards.json"))
    answers = {}
    for path in sorted(glob.glob(f"{work}/out_r*_*.tsv")):
        round_number = re.search(r"out_r(\d+)_", path).group(1)
        for row in csv.DictReader(open(path), delimiter="\t"):
            answers.setdefault(int(row["id"]), {})[round_number] = row
    rated, problems = [], 0
    for card in cards:
        if not card["word"]:
            continue
        got = answers.get(card["id"], {})
        if sorted(got) != ["1", "2"]:
            problems += 1
            continue
        first, second = got["1"], got["2"]
        rated.append({**card, "r1": int(first["rating"]), "r2": int(second["rating"]),
                      "score": (int(first["rating"]) + int(second["rating"])) / 2,
                      "g1": first["group"], "g2": second["group"],
                      "b1": first.get("better") or "", "b2": second.get("better") or "",
                      "f1": first.get("flag") or "", "f2": second.get("flag") or ""})
    json.dump(rated, open(f"{work}/rated.json", "w"), ensure_ascii=False, indent=1)
    far = [r for r in rated if abs(r["r1"] - r["r2"]) >= 3]
    both = [r for r in rated if r["b1"] and r["b2"]]
    one = [r for r in rated if bool(r["b1"]) != bool(r["b2"])]
    print(f"{len(rated)} cards rated twice; not rated twice: {problems}; ratings 3 or more apart: {len(far)}; "
          f"replacement proposed by both: {len(both)}, by one: {len(one)}")
    for r in far:
        print(f"  look again: {r['id']} {r['en']} = {r['word']} ({r['r1']}/{r['r2']})")


if __name__ == "__main__":
    command, work, *rest = sys.argv[1:]
    {"fetch": fetch, "correct": correct, "batch": batch, "combine": combine}[command](work, *rest)
