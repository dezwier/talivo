"""The Cards tab's charts: how far each level is, under the filters.

Each level answers with a few headline numbers, rows for its charts, and the candidate counts of
its generate button (``candidates``: what the newest model would make under the filters, only in
languages and language pairs some user has). With several topics picked, the lemma and card
levels also answer a row per language (pair) and topic, a pack: ``_per_pack``.
"""

from __future__ import annotations

from collections import Counter, defaultdict
from dataclasses import replace
from typing import Any

from sqlalchemy import case, exists, func, select
from sqlmodel import Session

from app.crons.topic_filter import topic_level_key
from app.models.models import (
    Concept,
    ConceptImage,
    ConceptTopic,
    GrammarBreakdown,
    Lemma,
    LemmaVersion,
    Topic,
)
from app.services.admin_cards.candidates import (
    count_breakdown_candidates,
    count_breakdown_pairs,
    count_image_candidates,
    lemma_states,
    typed_to_make,
)
from app.services.admin_cards.filters import (
    MISSING,
    CardsFilter,
    concept_clauses,
    image_clauses,
    language_names,
    language_speakers,
    lemma_clauses,
    lemma_languages,
    made_by,
    native_languages,
    text_model,
    users_by_language,
    users_by_pair,
)
from app.services.admin_cards.prompt_filters import (
    breakdown_prompt,
    lemma_prompt,
    lemma_versions,
    prompt_counts,
    prompt_fields,
)
from app.services.ai_model_service import current_model
from app.services.breakdown_visibility import visible_breakdown_clause

TOP_TOPICS = 20


def _image_state():
    model = current_model("image")
    return case(
        (exists().where(ConceptImage.concept_id == Concept.id, ConceptImage.model == model), "current"),
        (exists().where(ConceptImage.concept_id == Concept.id), "older"),
        else_="none",
    )


def _stack(rows: list[tuple[Any, str, int]]) -> list[dict[str, Any]]:
    """(key, state, count) rows -> [{"key", <state>: count, ...}] in first-seen key order."""
    out: dict[str, dict[str, Any]] = {}
    for key, state, count in rows:
        label = str(key) if key not in (None, "") else "—"
        row = out.setdefault(label, {"key": label})
        row[state] = row.get(state, 0) + int(count)
    return list(out.values())


def concept_level(session: Session, f: CardsFilter) -> dict[str, Any]:
    state = _image_state().label("state")
    where = [*concept_clauses(f), *image_clauses(f)]
    totals = dict(session.exec(select(state, func.count(Concept.id)).where(*where).group_by(state)).all())
    by_cefr = session.exec(
        select(Concept.cefr, state, func.count(Concept.id)).where(*where)
        .group_by(Concept.cefr, state).order_by(Concept.cefr)
    ).all()
    by_word_type = session.exec(
        select(Concept.word_type, state, func.count(Concept.id)).where(*where)
        .group_by(Concept.word_type, state).order_by(Concept.word_type)
    ).all()
    topic_counts = session.exec(
        select(Topic.name, state, func.count(Concept.id))
        .select_from(Concept)
        .join(ConceptTopic, ConceptTopic.concept_id == Concept.id)
        .join(Topic, Topic.id == ConceptTopic.topic_id)
        .where(*where)
        .group_by(Topic.name, state)
    ).all()
    topic_totals: Counter[str] = Counter()
    for name, _state, count in topic_counts:
        topic_totals[name] += int(count)
    top = {name for name, _ in topic_totals.most_common(TOP_TOPICS)}
    by_topic = sorted(
        (row for row in topic_counts if row[0] in top), key=lambda r: topic_level_key(r[0]),
    )
    return {
        "total": sum(int(v) for v in totals.values()),
        "image": {s: int(totals.get(s, 0)) for s in ("current", "older", "none")},
        "image_model": current_model("image"),
        "by_cefr": _stack(by_cefr),
        "by_word_type": _stack(by_word_type),
        "by_topic": _stack(by_topic),
        "candidates": count_image_candidates(session, f),
    }


def _packs(session: Session, f: CardsFilter) -> list[tuple[int, str, tuple]]:
    """(topic id, name, order) of the filter's topics when it picks several, in the order the
    generators take them (``priority``): public first, then the lower level. A row per language
    (pair) and pack then says how far each pack is; fewer picked topics need no split."""
    if len(f.topic_ids) < 2:
        return []
    rows = session.exec(select(Topic.id, Topic.name, Topic.visibility).where(Topic.id.in_(f.topic_ids))).all()
    packs = [
        (int(tid), name or "", (0 if str(getattr(vis, "value", vis)) == "public" else 1, topic_level_key(name)))
        for tid, name, vis in rows
    ]
    return sorted(packs, key=lambda p: (p[2], p[0]))


def _per_pack(session: Session, f: CardsFilter, rows_of, order) -> list[dict[str, Any]]:
    """``rows_of`` under each of the filter's packs alone, each row with its pack, in the
    generators' order: languages (pairs) some user has first, then pack by pack, then ``order``
    (more users, then more speakers). A concept on two of the packs counts in both: a row is what
    its generate button (the filters with that one topic) works on."""
    out: list[tuple[tuple, dict[str, Any]]] = []
    for topic_id, name, pack_order in _packs(session, f):
        for row in rows_of(replace(f, topic_ids=(topic_id,))):
            users, rest = order(row)
            out.append(((0 if users > 0 else 1, pack_order, topic_id, -users, *rest), {**row, "topic_id": topic_id, "topic": name}))
    return [row for _key, row in sorted(out, key=lambda item: item[0])]


def _lemma_rows(session: Session, f: CardsFilter, names: dict, users: dict, speakers: dict) -> list[dict[str, Any]]:
    """A row per lemma language under the filters: its lemmas by state, the prompt versions of
    the model's, its audio, its users and what its generate button makes."""
    refresh: set = set()
    states = lemma_states(session, f, refresh=refresh)
    refresh_counts = Counter(lang for _, lang in refresh)
    # Lemmas typed by hand that the admin's buttons make again (``stale_prompts``).
    refresh_counts.update(lang for key in typed_to_make(session, f) if states.get(key) == "human" for lang in [key[1]])
    sel = made_by(f)
    by_lang: dict[str, Counter[str]] = defaultdict(Counter)
    for (_cid, lang), state in states.items():
        by_lang[lang][state] += 1
    langs = lemma_languages(session, f)
    where = [*lemma_clauses(f), *lemma_prompt(session, f), func.lower(Lemma.language_code).in_(langs)]
    lang_col = func.lower(Lemma.language_code)
    audio = dict(session.exec(
        select(lang_col, func.count(Lemma.id)).where(*where, Lemma.audio_mtime.isnot(None)).group_by(lang_col)
    ).all())
    # The instructions behind the versions the first bar calls "by the model" (or the picked model).
    prompts = prompt_counts([] if sel == MISSING else session.exec(
        select(lang_col, LemmaVersion.prompt_version, func.count(LemmaVersion.lemma_id))
        .join(Lemma, Lemma.id == LemmaVersion.lemma_id)
        .where(*lemma_clauses(f), lang_col.in_(langs), *lemma_versions(session, f),
               LemmaVersion.model == (sel or text_model(f)))
        .group_by(lang_col, LemmaVersion.prompt_version)
    ).all())

    def to_make_in(lang: str) -> int:
        """What the generate button makes in this language; with "only languages with users" on,
        nothing where no user has it."""
        spoken = sum(users.get(lang, {}).values())
        count = by_lang[lang]["missing"] + by_lang[lang]["older"]
        count += refresh_counts[lang]
        return count if spoken or not f.user_languages else 0

    return [
        {
            "key": lang,
            "name": names.get(lang, lang.upper()),
            **{s: int(by_lang[lang].get(s, 0)) for s in ("current", "older", "human", "missing")},
            **prompt_fields(prompts[lang]),
            "audio": int(audio.get(lang, 0)),
            "users_native": users.get(lang, {}).get("native", 0),
            "users_learning": users.get(lang, {}).get("learning", 0),
            "speakers": speakers.get(lang, 0),
            # What this row's generate button makes with the newest model.
            "to_make": to_make_in(lang),
        }
        for lang in sorted(by_lang, key=lambda code: names.get(code, code))
    ]


def lemma_level(session: Session, f: CardsFilter) -> dict[str, Any]:
    names = language_names(session)
    users = users_by_language(session)
    speakers = language_speakers(session)
    rows = _lemma_rows(session, f, names, users, speakers)
    sel = made_by(f)
    langs = lemma_languages(session, f)
    lang_col = func.lower(Lemma.language_code)
    where = [*lemma_clauses(f), *lemma_prompt(session, f), lang_col.in_(langs)]
    kinds = session.exec(select(Lemma.entry_kind, func.count(Lemma.id)).where(*where).group_by(Lemma.entry_kind)).all()
    models = [] if sel == MISSING else session.exec(
        select(LemmaVersion.model, func.count(LemmaVersion.lemma_id))
        .join(Lemma, Lemma.id == LemmaVersion.lemma_id)
        .where(*lemma_clauses(f), lang_col.in_(langs), *lemma_versions(session, f),
               *([LemmaVersion.model == sel] if sel else []))
        .group_by(LemmaVersion.model).order_by(func.count(LemmaVersion.lemma_id).desc())
    ).all()
    states = ("current", "older", "human", "missing")
    totals = {s: sum(row[s] for row in rows) for s in states}
    return {
        "total": sum(totals.values()) - totals["missing"],  # lemmas that exist; missing ones apart
        "states": totals,
        "text_model": text_model(f),
        "by_language": rows,
        # With several topics picked: a row per language and pack, in the generators' order.
        "by_language_topic": _per_pack(
            session, f, lambda one: _lemma_rows(session, one, names, users, speakers),
            lambda row: (row["users_native"] + row["users_learning"], (-row["speakers"], row["name"])),
        ),
        "by_entry_kind": [{"key": str(getattr(k, "value", k)), "count": int(n)} for k, n in kinds],
        "by_model": [{"key": str(m), "count": int(n)} for m, n in models],
        "candidates": sum(row["to_make"] for row in rows),
    }


def _card_pairs(session: Session, f: CardsFilter, users: dict) -> list[dict[str, Any]]:
    """A row per (lemma language, explanation language) under the filters: its cards by state,
    the prompt versions of the notes made, its users and what its generate button makes."""
    pairs = count_breakdown_pairs(session, f)
    langs = lemma_languages(session, f)
    lang_col = func.lower(Lemma.language_code)
    sel = made_by(f)
    native_col = func.lower(GrammarBreakdown.explanation_language_code)
    prompts = prompt_counts([] if sel == MISSING else [
        ((lang, native), version, count) for lang, native, version, count in session.exec(
            select(lang_col, native_col, GrammarBreakdown.prompt_version, func.count(GrammarBreakdown.id))
            .join(Lemma, Lemma.id == GrammarBreakdown.lemma_id)
            .where(*lemma_clauses(f), lang_col.in_(langs), visible_breakdown_clause(), *breakdown_prompt(session, f))
            .where(native_col.in_(native_languages(session, f)))
            .where(*([GrammarBreakdown.model == sel] if sel else []))
            .group_by(lang_col, native_col, GrammarBreakdown.prompt_version)
        ).all()
    ])

    def to_make_in(lang: str, native: str) -> int:
        """What the pair's generate button makes; with "only languages with users" on, nothing
        where no user has the pair."""
        wanted = users.get((native, lang), 0) or not f.user_languages
        return count_breakdown_candidates(pairs[(lang, native)]) if wanted else 0

    return [
        {
            "language": lang, "native": native, "total": cell["total"],
            "current": cell["current"], "older": cell["older"],
            "missing": cell["total"] - cell["current"] - cell["older"],
            **prompt_fields(prompts[(lang, native)]),
            "users": users.get((native, lang), 0),  # users with this native and learning language
            "to_make": to_make_in(lang, native),
        }
        for (lang, native), cell in sorted(pairs.items())
    ]


def card_level(session: Session, f: CardsFilter) -> dict[str, Any]:
    names = language_names(session)
    users = users_by_pair(session)
    speakers = language_speakers(session)
    pairs = _card_pairs(session, f, users)
    langs = lemma_languages(session, f)
    lang_col = func.lower(Lemma.language_code)
    sel = made_by(f)
    writer = func.coalesce(GrammarBreakdown.generated_by, GrammarBreakdown.model)
    models = [] if sel == MISSING else session.exec(
        select(writer, func.count(GrammarBreakdown.id))
        .join(Lemma, Lemma.id == GrammarBreakdown.lemma_id)
        .where(*lemma_clauses(f), lang_col.in_(langs), visible_breakdown_clause(), *breakdown_prompt(session, f))
        .where(func.lower(GrammarBreakdown.explanation_language_code).in_(native_languages(session, f)))
        .where(*([GrammarBreakdown.model == sel] if sel else []))
        .group_by(writer).order_by(func.count(GrammarBreakdown.id).desc())
    ).all()
    total, current, older = (sum(int(p[key]) for p in pairs) for key in ("total", "current", "older"))
    return {
        "total": total,
        "states": {"current": current, "older": older, "missing": total - current - older},
        "text_model": text_model(f),
        "pairs": pairs,
        # With several topics picked: a row per pair and pack, in the generators' order.
        "topic_pairs": _per_pack(
            session, f, lambda one: _card_pairs(session, one, users),
            lambda row: (
                row["users"],
                (-speakers.get(row["language"], 0), -speakers.get(row["native"], 0), row["language"], row["native"]),
            ),
        ),
        "language_names": {code: names.get(code, code.upper()) for p in pairs for code in (p["language"], p["native"])},
        "by_model": [{"key": str(m), "count": int(n)} for m, n in models],
        "candidates": sum(p["to_make"] for p in pairs),
    }
