"""Quality control of a level's lemmas in one language: prepare the review batches and combine
what the reviewers found.

    python qc.py fetch   <work> <language> <band>           # -> <work>/cards.json (as learners see them)
    python qc.py batch   <work> [--size 125]                # -> <work>/qc_r<round>_<n>.tsv, two rounds
    python qc.py combine <work>                             # found_r*_*.tsv -> <work>/findings.json + .md

Needs TALIVO_HOST and API_CLIENT_SECRET in the environment, as ../language-pack-order/cards.py.
"""
import collections
import csv
import glob
import json
import os
import random
import re
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "language-pack-order"))
from cards import fetch  # noqa: E402

FIELDS = ("word", "ipa", "description", "example")
COLUMNS = ["id", "english", "part_of_speech", "meaning", "word", "ipa", "description", "example", "gender", "variant"]


def batch(work, size=125, seeds=(7, 23)):
    cards = [c for c in json.load(open(f"{work}/cards.json")) if c["word"]]
    for round_number, seed in enumerate(seeds, start=1):
        mixed = cards[:]
        random.Random(seed).shuffle(mixed)
        for index in range(0, len(mixed), size):
            with open(f"{work}/qc_r{round_number}_{index // size + 1}.tsv", "w", newline="") as handle:
                writer = csv.writer(handle, delimiter="\t")
                writer.writerow(COLUMNS)
                for c in mixed[index:index + size]:
                    writer.writerow([c["id"], c["en"], c["pos"], c["desc"], c["word"], c["ipa"], c["description"],
                                     c["example"], c.get("gender") or "", c.get("variant") or ""])
    print("batches written; one fresh reviewer per batch with rubric.md, answers as found_r<round>_<n>.tsv")


def combine(work):
    cards = {c["id"]: c for c in json.load(open(f"{work}/cards.json"))}
    found = collections.defaultdict(dict)  # (id, field) -> {round: (new, reason)}
    checked = collections.Counter()
    for path in sorted(glob.glob(f"{work}/found_r*_*.tsv")):
        round_number = re.search(r"found_r(\d+)_", path).group(1)
        for row in csv.DictReader(open(path, encoding="utf-8"), delimiter="\t"):
            if row["field"] == "checked":
                checked[round_number] += int(row["new_value"])
                continue
            if int(row["id"]) in cards and row["field"] in FIELDS:
                found[(int(row["id"]), row["field"])][round_number] = (row["new_value"].strip(), (row.get("reason") or "").strip())
    findings = []
    for (card_id, field), rounds in sorted(found.items()):
        card = cards[card_id]
        values = [v for v, _ in rounds.values()]
        findings.append({
            "id": card_id, "english": card["en"], "pos": card["pos"], "field": field, "now": card[field],
            "word": card["word"], "by": len(rounds), "agree": len(rounds) == 2 and values[0] == values[1],
            "proposals": {r: {"new": v, "reason": why} for r, (v, why) in sorted(rounds.items())},
        })
    json.dump(findings, open(f"{work}/findings.json", "w"), ensure_ascii=False, indent=1)
    with open(f"{work}/findings.md", "w", encoding="utf-8") as out:
        for f in sorted(findings, key=lambda f: (-f["by"], f["field"], f["id"])):
            proposals = " | ".join(f"r{r}: {p['new']} ({p['reason']})" for r, p in f["proposals"].items())
            out.write(f"- {f['id']} {f['english']} [{f['pos']}] {f['field']} by {f['by']}: {f['now']} -> {proposals}\n")
    per_field = collections.Counter((f["field"], f["by"]) for f in findings)
    print(f"cards checked per round: {dict(checked)}; findings: {len(findings)} on {len({f['id'] for f in findings})} cards")
    for field in FIELDS:
        print(f"  {field}: by both reviewers {per_field[(field, 2)]}, by one {per_field[(field, 1)]}")


if __name__ == "__main__":
    command, work, *rest = sys.argv[1:]
    {"fetch": fetch, "batch": batch, "combine": combine}[command](work, *rest)
