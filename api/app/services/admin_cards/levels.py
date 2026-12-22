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
    breakdown_candidates,
    count_breakdown_candidates,
    count_breakdown_pairs,
    count_image_candidates,
    lemma_candidates,
    lemma_states,
    typed_to_make,
)
from app.services.admin_cards.filters import (
    MISSING,
    CardsFilter,
    concept_clauses,
    followed_topics,
    image_clauses,
    language_names,
    language_speakers,
    lemma_clauses,
    lemma_languages,
    made_by,
    native_languages,
    text_model,
    topic_followers,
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
from app.services.breakdown_visibility import both_lemmas_clause, visible_breakdown_clause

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


MAX_PACKS = 12  # pack rows are counted pack by pack: more than this is too slow for one page


def _pack_ids(session: Session, f: CardsFilter) -> list[int]:
    """The topics the rows are split by: the filter's; without a topic filter the topics that hold
    a concept under the filter's CEFR levels, word types and term, with "only languages and
    topics with users" only those some user follows or owns."""
    if f.topic_ids:
        return list(f.topic_ids)
    stmt = (
        select(ConceptTopic.topic_id).distinct()
        .join(Concept, Concept.id == ConceptTopic.concept_id).where(*concept_clauses(f))
    )
    if f.user_languages:
        stmt = stmt.where(ConceptTopic.topic_id.in_(followed_topics()))
    return [int(row[0]) for row in session.exec(stmt).all()]


def _all_packs(session: Session, f: CardsFilter) -> list[tuple[int, str, tuple]]:
    """(topic id, name, order) of ``_pack_ids``, in the order the generators take them
    (``priority``): public first, then the lower level."""
    ids = _pack_ids(session, f)
    if not ids:
        return []
    rows = session.exec(select(Topic.id, Topic.name, Topic.visibility).where(Topic.id.in_(ids))).all()
    packs = [
        (int(tid), name or "", (0 if str(getattr(vis, "value", vis)) == "public" else 1, topic_level_key(name)))
        for tid, name, vis in rows
    ]
    return sorted(packs, key=lambda p: (p[2], p[0]))


def _packs(session: Session, f: CardsFilter) -> list[tuple[int, str, tuple]]:
    """The packs that get rows: a row per language (pair) and pack says how far each pack is.
    Every picked topic; without a topic filter the ``MAX_PACKS`` most followed ones (then in
    order), whatever they hold: a sentences pack with users gets its rows before a words pack
    with fewer."""
    packs = _all_packs(session, f)
    if f.topic_ids or len(packs) <= MAX_PACKS:
        return packs
    followers = topic_followers(session, [p[0] for p in packs])
    top = sorted(packs, key=lambda p: (-followers.get(p[0], 0), p[2], p[0]))[:MAX_PACKS]
    return sorted(top, key=lambda p: (p[2], p[0]))


def _packs_left_out(session: Session, f: CardsFilter) -> int:
    """How many packs under the filters got no rows (``MAX_PACKS``)."""
    return 0 if f.topic_ids else max(0, len(_all_packs(session, f)) - MAX_PACKS)


def _nightly(f: CardsFilter) -> CardsFilter:
    """The filters as a nightly job has them: no model or prompt filter, and prompt versions make
    nothing stale. The rows are ordered by this, whatever the view narrows to."""
    return replace(f, stale_prompts=False, prompt_status="", model="")


def _first_places(items: list[tuple], keys_of) -> dict:
    """Row key -> the place of its first item in the work list ``items``."""
    first: dict = {}
    for place, item in enumerate(items):
        for key in keys_of(item):
            first.setdefault(key, place)
    return first


def _in_order(rows: list[tuple[tuple, Any, dict[str, Any]]], first: dict, *, sort: bool) -> list[dict[str, Any]]:
    """(tie-break, key, row) -> the rows, each with ``order``: its place when the rows go as a
    nightly job would make them: by the first item of the row in the job's work list
    (``priority``: more users on the topic, public topic, level, missing before older), rows the job
    has nothing to make for last, by their tie-break. With ``sort`` the rows come in that order."""
    ranked = sorted(range(len(rows)), key=lambda i: (first.get(rows[i][1], float("inf")), rows[i][0]))
    place = {i: n for n, i in enumerate(ranked)}
    return [{**rows[i][2], "order": place[i]} for i in (ranked if sort else range(len(rows)))]


def _per_pack(session: Session, f: CardsFilter, rows_of, tie_break, key_of, first: dict) -> list[dict[str, Any]]:
    """``rows_of`` under each of the filter's packs alone, each row with its pack, in the order a
    nightly job would make them (``_in_order``). A concept on two of the packs counts in both: a
    row is what its generate button (the filters with that one topic) works on."""
    out: list[tuple[tuple, Any, dict[str, Any]]] = []
    for topic_id, name, pack_order in _packs(session, f):
        for row in rows_of(replace(f, topic_ids=(topic_id,))):
            users, rest = tie_break(row)
            out.append((
                (0 if users > 0 else 1, -users, pack_order, topic_id, *rest), (topic_id, key_of(row)),
                {**row, "topic_id": topic_id, "topic": name},
            ))
    return _in_order(out, first, sort=True)


def _pack_keys(session: Session, f: CardsFilter, column) -> dict[int, list[int]]:
    """``column`` (a concept's or a lemma's id) -> the packs with rows (``_packs``) it is on."""
    pack_ids = [p[0] for p in _packs(session, f)]
    if not pack_ids:
        return {}
    stmt = select(column, ConceptTopic.topic_id).where(ConceptTopic.topic_id.in_(pack_ids))
    if column is Lemma.id:
        stmt = stmt.join(Lemma, Lemma.concept_id == ConceptTopic.concept_id)
    out: dict[int, list[int]] = defaultdict(list)
    for key, topic_id in session.exec(stmt).all():
        out[int(key)].append(int(topic_id))
    return out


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
        """What the generate button makes in this language (the states are already only what
        users have, with "only languages and topics with users" on)."""
        return by_lang[lang]["missing"] + by_lang[lang]["older"] + refresh_counts[lang]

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
    # The rows' users: who speaks or learns the language and has the row's topic (one of the
    # filter's; any topic without a topic filter).
    users = users_by_language(session, f.topic_ids)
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
    # The nightly job's work list places the rows (``_in_order``).
    work = lemma_candidates(session, _nightly(f))
    packs = _pack_keys(session, f, ConceptTopic.concept_id)

    def tie_break(row: dict[str, Any]) -> tuple:
        return (row["users_native"] + row["users_learning"], (-row["speakers"], row["name"]))

    return {
        "total": sum(totals.values()) - totals["missing"],  # lemmas that exist; missing ones apart
        "states": totals,
        "text_model": text_model(f),
        "by_language": _in_order(
            [((0 if tie_break(r)[0] > 0 else 1, -tie_break(r)[0], *tie_break(r)[1]), r["key"], r) for r in rows],
            _first_places(work, lambda item: [item[1]]), sort=False,
        ),
        # A row per language and pack (``_packs``).
        "by_language_topic": _per_pack(
            session, f,
            lambda one: _lemma_rows(session, one, names, users_by_language(session, one.topic_ids), speakers),
            tie_break,
            lambda row: row["key"],
            _first_places(work, lambda item: [(topic, item[1]) for topic in packs.get(item[0], [])]),
        ),
        "by_entry_kind": [{"key": str(getattr(k, "value", k)), "count": int(n)} for k, n in kinds],
        "by_model": [{"key": str(m), "count": int(n)} for m, n in models],
        "candidates": sum(row["to_make"] for row in rows),
        "packs_left_out": _packs_left_out(session, f),
        # What the tab's own Generate button makes: only what users have (a row's button makes
        # the rest of its row).
        "candidates_users": sum(
            row["to_make"]
            for row in (rows if f.user_languages else _lemma_rows(
                session, replace(f, user_languages=True), names, users, speakers,
            ))
        ),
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
            .where(native_col.in_(native_languages(session, f)), both_lemmas_clause(native_col))
            .where(*([GrammarBreakdown.model == sel] if sel else []))
            .group_by(lang_col, native_col, GrammarBreakdown.prompt_version)
        ).all()
    ])

    def to_make_in(lang: str, native: str) -> int:
        """What the pair's generate button makes (the counts are already only what users have,
        with "only languages and topics with users" on)."""
        return count_breakdown_candidates(pairs[(lang, native)])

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
    users = users_by_pair(session, f.topic_ids)  # with the row's topic, as the lemma rows'
    speakers = language_speakers(session)
    pairs = _card_pairs(session, f, users)
    langs = lemma_languages(session, f)
    lang_col = func.lower(Lemma.language_code)
    sel = made_by(f)
    native_col = func.lower(GrammarBreakdown.explanation_language_code)
    writer = func.coalesce(GrammarBreakdown.generated_by, GrammarBreakdown.model)
    models = [] if sel == MISSING else session.exec(
        select(writer, func.count(GrammarBreakdown.id))
        .join(Lemma, Lemma.id == GrammarBreakdown.lemma_id)
        .where(*lemma_clauses(f), lang_col.in_(langs), visible_breakdown_clause(), *breakdown_prompt(session, f))
        .where(native_col.in_(native_languages(session, f)), both_lemmas_clause(native_col))
        .where(*([GrammarBreakdown.model == sel] if sel else []))
        .group_by(writer).order_by(func.count(GrammarBreakdown.id).desc())
    ).all()
    total, current, older = (sum(int(p[key]) for p in pairs) for key in ("total", "current", "older"))
    # The nightly job's work list places the rows (``_in_order``); only pairs some user has are
    # listed (the others follow, by speakers: every lemma in every language is too much to list).
    work = breakdown_candidates(session, replace(_nightly(f), user_languages=True))
    packs = _pack_keys(session, f, Lemma.id)

    def tie_break(row: dict[str, Any]) -> tuple:
        return (
            row["users"],
            (-speakers.get(row["language"], 0), -speakers.get(row["native"], 0), row["language"], row["native"]),
        )

    def pair(row: dict[str, Any]) -> tuple[str, str]:
        return (row["language"], row["native"])

    return {
        "total": total,
        "states": {"current": current, "older": older, "missing": total - current - older},
        "text_model": text_model(f),
        "pairs": _in_order(
            [((0 if tie_break(p)[0] > 0 else 1, -tie_break(p)[0], *tie_break(p)[1]), pair(p), p) for p in pairs],
            _first_places(work, lambda item: [(item[1], item[2])]), sort=False,
        ),
        # A row per pair and pack (``_packs``).
        # Without picked topics only pairs with users on the pack (all the admin shows): every
        # pair of every pack under a CEFR level is tens of thousands of rows.
        "topic_pairs": [p for p in _per_pack(
            session, f, lambda one: _card_pairs(session, one, users_by_pair(session, one.topic_ids)), tie_break, pair,
            _first_places(work, lambda item: [(topic, (item[1], item[2])) for topic in packs.get(item[0], [])]),
        ) if f.topic_ids or p["users"] > 0],
        "language_names": {code: names.get(code, code.upper()) for p in pairs for code in (p["language"], p["native"])},
        "by_model": [{"key": str(m), "count": int(n)} for m, n in models],
        "candidates": sum(p["to_make"] for p in pairs),
        "packs_left_out": _packs_left_out(session, f),
        # What the tab's own Generate button makes: only what users have.
        "candidates_users": sum(
            p["to_make"]
            for p in (pairs if f.user_languages else _card_pairs(session, replace(f, user_languages=True), users))
        ),
    }
