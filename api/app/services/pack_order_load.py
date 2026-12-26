"""Load a learning language's own pack order, and the word corrections that go with it, from the
files in ``app/data`` (a migration calls these; see services/pack_view.py for what the order does).

- ``app/data/pack_orders/<language>_<band>.csv``: ``concept_id, place`` (the other columns are for
  the reader: the word judged, its scores, its block).
- ``app/data/lemma_corrections/<language>_<band>.csv``: ``concept_id, old_text`` (the word shown
  now) and what changes: ``text`` (a new word; empty or equal to ``old_text`` keeps the word),
  ``ipa, description, example_sentence`` and a column per other script of the language
  (``latin_translit``, ``hiragana``). An empty cell changes nothing.

Both can run again: a correction applies only while the lemma still shows ``old_text``, and an
order replaces the one before it. Plain SQL on a connection, so a migration can call them.
"""

from __future__ import annotations

import csv
import json
import re
from datetime import datetime
from pathlib import Path
from typing import Any

import sqlalchemy as sa

_DATA = Path(__file__).resolve().parents[1] / "data"
_PACK = re.compile(r"^([A-C][12])\.(\d+) Vocab$", re.IGNORECASE)
PACK_SIZE = 100


def read_csv(name: str) -> list[dict[str, str]]:
    """The rows of ``app/data/<name>``."""
    with open(_DATA / name, encoding="utf-8", newline="") as handle:
        return list(csv.DictReader(handle))


def _packs(bind, band: str) -> list[tuple[int, int]]:
    """(pack number, topic id) of the band's public vocab packs, by number."""
    rows = bind.execute(
        sa.text("SELECT id, name FROM topic WHERE visibility = 'public' AND word_type = 'words'")
    ).fetchall()
    packs = []
    for topic_id, name in rows:
        match = _PACK.match((name or "").strip())
        if match and match.group(1).upper() == band.upper():
            packs.append((int(match.group(2)), int(topic_id)))
    return sorted(packs)


def apply_order(bind, language: str, band: str, rows: list[dict[str, Any]]) -> tuple[int, list[str]]:
    """Give the language its own order of the band: a place for every lemma of the language on
    each listed card, and the band's packs listed with the places they hold. Returns how many
    cards got a place, and a line per card that has no lemma of the language (it joins the
    last pack). Without packs of the band, nothing is written."""
    packs = _packs(bind, band)
    if not packs:
        return 0, [f"no {band} packs: order of {language} not loaded"]
    topic_ids = [topic_id for _, topic_id in packs]
    in_packs = sa.text(
        "UPDATE lemma SET pack_place = NULL WHERE language_code = :language AND pack_place IS NOT NULL "
        "AND concept_id IN (SELECT concept_id FROM concept_topic WHERE topic_id IN :topics)"
    ).bindparams(sa.bindparam("topics", expanding=True))
    bind.execute(in_packs, {"language": language, "topics": topic_ids})
    placed, notes = 0, []
    for row in rows:
        changed = bind.execute(
            sa.text("UPDATE lemma SET pack_place = :place WHERE concept_id = :concept AND language_code = :language"),
            {"place": int(row["place"]), "concept": int(row["concept_id"]), "language": language},
        ).rowcount
        if changed:
            placed += 1
        else:
            notes.append(f"card {row['concept_id']} has no {language} lemma: no place")
    bind.execute(
        sa.text("DELETE FROM pack_language_order WHERE language_code = :language AND band = :band"),
        {"language": language, "band": band.upper()},
    )
    for index, (_, topic_id) in enumerate(packs):
        bind.execute(
            sa.text(
                "INSERT INTO pack_language_order (language_code, topic_id, band, first_place, is_last) "
                "VALUES (:language, :topic, :band, :first, :last)"
            ),
            {
                "language": language, "topic": topic_id, "band": band.upper(),
                "first": index * PACK_SIZE + 1, "last": index == len(packs) - 1,
            },
        )
    from app.services.pack_view import forget_ordered_languages

    forget_ordered_languages()
    return placed, notes


def _shown_texts(bind, lemma_id: int, script_id: int) -> set[str]:
    """The lemma's text in a script as its stored model versions have it: what a learner may be
    shown instead of the lemma's own text (lemma_service/versions.py)."""
    texts = set()
    rows = bind.execute(sa.text("SELECT content FROM lemma_version WHERE lemma_id = :lemma"), {"lemma": lemma_id})
    for (content,) in rows.fetchall():
        try:
            scripts = (json.loads(content or "{}") or {}).get("scripts") or {}
        except (TypeError, ValueError):
            continue
        text = scripts.get(str(script_id))
        if isinstance(text, str) and text.strip():
            texts.add(text.strip())
    return texts


def _set_in_versions(bind, lemma_id: int, fields: dict[str, str], example: str) -> bool:
    """Write the corrected fields into each stored model version of the lemma, so no version
    shows the old value in their place. True when a version changed."""
    changed = False
    rows = bind.execute(sa.text("SELECT model, content FROM lemma_version WHERE lemma_id = :lemma"), {"lemma": lemma_id})
    for model, content in rows.fetchall():
        try:
            data = json.loads(content or "{}")
        except (TypeError, ValueError):
            continue
        if not isinstance(data, dict):
            continue
        before = json.dumps(data, sort_keys=True)
        data.update(fields)
        if example and isinstance(data.get("word"), dict):
            data["word"]["example_sentence"] = example
        if json.dumps(data, sort_keys=True) != before:
            bind.execute(
                sa.text("UPDATE lemma_version SET content = :content WHERE lemma_id = :lemma AND model = :model"),
                {"content": json.dumps(data, ensure_ascii=False), "lemma": lemma_id, "model": model},
            )
            changed = True
    return changed


def apply_corrections(bind, language: str, rows: list[dict[str, Any]]) -> tuple[int, list[str]]:
    """Correct the listed cards' lemma in ``language``. ``old_text`` is the word learners see
    now: the lemma's own text, or the text of one of its model versions (the app shows the
    newest model's version over an older own text). A lemma that shows it in neither is left
    alone (and reported, unless it already shows the new word).

    A new word (``text``) makes the lemma one typed by hand: its own text in every script given,
    pronunciation, description and example are set, and its stored model versions go, because
    a version that happens to hold the same text would make the correction count as model
    output and show another model's old word instead (lemma_service/versions.py); a hand-typed
    lemma is never made again by the model (crons/jobs/vocab_lemma.py). The forms and variant
    generated for the old word go too.

    Without a new word, only the fields given change (pronunciation, description, example): in
    the lemma's own rows and in each of its model versions, which stay. The forms stay.

    Grammar breakdowns go when the word or the description changes, as after any edit. Audio
    follows the text spoken. Returns how many lemmas changed and a line per card left alone."""
    scripts = bind.execute(
        sa.text(
            "SELECT s.code, s.id, ls.is_default FROM language_script ls JOIN script s ON s.id = ls.script_id "
            "WHERE ls.language_code = :language"
        ),
        {"language": language},
    ).fetchall()
    script_ids = {code: int(script_id) for code, script_id, _ in scripts}
    default_id = next((int(script_id) for _, script_id, is_default in scripts if is_default), None)
    if default_id is None:
        return 0, [f"{language} has no default script: no corrections"]
    changed, notes = 0, []
    for row in rows:
        concept_id, old = int(row["concept_id"]), row["old_text"].strip()
        new = (row.get("text") or "").strip() or old
        lemmas = bind.execute(
            sa.text(
                "SELECT l.id, ls.text, l.ipa, l.description FROM lemma l JOIN lemma_script ls ON ls.lemma_id = l.id "
                "AND ls.script_id = :script WHERE l.concept_id = :concept AND l.language_code = :language"
            ),
            {"script": default_id, "concept": concept_id, "language": language},
        ).fetchall()
        targets = [
            lemma
            for lemma in lemmas
            if (lemma[1] or "").strip() == old or old in _shown_texts(bind, int(lemma[0]), default_id)
        ]
        if not targets:
            if not any((lemma[1] or "").strip() == new for lemma in lemmas):
                shown = ", ".join((lemma[1] or "").strip() for lemma in lemmas) or "no lemma"
                notes.append(f"card {concept_id}: expected {old}, found {shown}: left alone")
            continue
        fields = {key: row[key].strip() for key in ("ipa", "description") if (row.get(key) or "").strip()}
        example = (row.get("example_sentence") or "").strip()
        for lemma_id, _, ipa, description in targets:
            lemma_id = int(lemma_id)
            now = {"ipa": (ipa or "").strip(), "description": (description or "").strip()}
            differs = any(now[key] != value for key, value in fields.items())
            if example:
                shown = bind.execute(
                    sa.text("SELECT example_sentence FROM lemma_word WHERE lemma_id = :lemma"), {"lemma": lemma_id}
                ).scalar()
                differs = differs or (shown or "").strip() != example
                bind.execute(
                    sa.text(
                        "INSERT INTO lemma_word (lemma_id) SELECT :lemma "
                        "WHERE NOT EXISTS (SELECT 1 FROM lemma_word WHERE lemma_id = :lemma)"
                    ),
                    {"lemma": lemma_id},
                )  # a lemma made without word details has no row to hold the example
                bind.execute(
                    sa.text("UPDATE lemma_word SET example_sentence = :example WHERE lemma_id = :lemma"),
                    {"example": example, "lemma": lemma_id},
                )
            sets = "".join(f", {key} = :{key}" for key in fields)
            bind.execute(
                sa.text(f"UPDATE lemma SET updated_at = :now{sets} WHERE id = :lemma"),
                {"now": datetime.utcnow(), "lemma": lemma_id, **fields},
            )
            if new != old:
                texts = {default_id: new}
                for code, script_id in script_ids.items():
                    if script_id != default_id and (row.get(code) or "").strip():
                        texts[script_id] = row[code].strip()
                for script_id, text in texts.items():
                    updated = bind.execute(
                        sa.text("UPDATE lemma_script SET text = :text WHERE lemma_id = :lemma AND script_id = :script"),
                        {"text": text, "lemma": lemma_id, "script": script_id},
                    ).rowcount
                    if not updated:
                        bind.execute(
                            sa.text("INSERT INTO lemma_script (lemma_id, script_id, text) VALUES (:lemma, :script, :text)"),
                            {"text": text, "lemma": lemma_id, "script": script_id},
                        )
                bind.execute(
                    sa.text(
                        "UPDATE lemma_word SET variant_kind = NULL, variant_text = NULL, details = NULL "
                        "WHERE lemma_id = :lemma"
                    ),
                    {"lemma": lemma_id},
                )
                bind.execute(sa.text("DELETE FROM lemma_version WHERE lemma_id = :lemma"), {"lemma": lemma_id})
                differs = True
            elif _set_in_versions(bind, lemma_id, fields, example):
                differs = True
            if new != old or (differs and "description" in fields):
                bind.execute(sa.text("DELETE FROM grammar_breakdown WHERE lemma_id = :lemma"), {"lemma": lemma_id})
            changed += differs
    return changed, notes
