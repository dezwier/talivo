"""What each generate button of the Cards tab would make, given the filters.

Every level has two modes. Without rerun a button fills what the current model has not made yet
(as the nightly prefill does); with rerun it also makes again what the current model already
made, in place of that version. What a person made is never redone: a learner's image (it may
be their photo) and a lemma typed by hand.

- image: concepts with a term, without the current image model's image;
- lemma: (concept, language) pairs without a lemma, or with an AI lemma that has no version of
  the current text model; an admin's manual run (``stale_prompts``) also makes again, in place,
  a lemma typed by hand (``typed_to_make``; never a learner's own card);
- breakdown: (lemma, explanation language) pairs of lemmas the current text model wrote, without
  its breakdown (a card shows only the notes of the model whose text it shows); only of
  concepts that also have a lemma in the explanation language.

With ``user_languages`` only languages (lemmas) and language pairs (cards) some user has are
listed; without it those come first, then the others. The nightly jobs list their work here too,
always with ``user_languages``, and ``priority`` orders it for both: a manual run starts with
exactly what the next night would make.
"""

from __future__ import annotations

from collections import Counter, defaultdict
from collections.abc import Iterable
from dataclasses import replace
from itertools import groupby
from typing import Literal

from sqlalchemy import and_, case, exists, func, literal, select
from sqlmodel import Session

from app.models.models import (
    Concept,
    ConceptImage,
    GrammarBreakdown,
    Lemma,
    LemmaVersion,
)
from app.services.admin_cards.filters import (
    MISSING,
    CardsFilter,
    concept_clauses,
    concept_ids_query,
    image_clauses,
    language_speakers,
    learner_concept_clause,
    lemma_clauses,
    lemma_languages,
    made_by,
    native_languages,
    once,
    topic_users,
)
from app.services.admin_cards.priority import (
    NO_TOPIC,
    Candidate,
    ordered,
    topic_order,
)
from app.services.admin_cards.prompt_filters import (
    breakdown_prompt,
    lemma_versions,
    stale_breakdown,
    stale_lemma_versions,
    target_prompt_matches,
)
from app.services.ai_model_service import current_model, model_order
from app.services.breakdown_visibility import (
    both_lemmas_clause,
    model_rank,
    newest_text_clause,
    visible_breakdown_clause,
)
from app.services.language_variants import pair_allowed, variant_groups
from app.services.pair_rank import pair_reach

LemmaState = Literal["current", "older", "human", "missing"]
JobKind = Literal["image", "lemma", "breakdown"]


# --- Concepts: images ---------------------------------------------------------------------------


def _image_candidates_query(f: CardsFilter):
    return (
        select(Concept.id, Concept.term)
        .where(*concept_clauses(f), *image_clauses(f), func.trim(Concept.term) != "")
        .where(~(exists().where(ConceptImage.concept_id == Concept.id) & learner_concept_clause()))
        .where(~exists().where(ConceptImage.concept_id == Concept.id, ConceptImage.model == current_model("image")))
    )


def count_image_candidates(session: Session, f: CardsFilter) -> int:
    sub = _image_candidates_query(f).subquery()
    return int(session.exec(select(func.count()).select_from(sub)).one()[0] or 0)


def image_candidates(session: Session, f: CardsFilter) -> list[tuple[int, str]]:
    """(concept_id, term)."""
    query = _image_candidates_query(f)
    sub = query.subquery()
    older = dict(session.exec(
        select(ConceptImage.concept_id, func.min(model_rank(ConceptImage.model, model_order("image"))))
        .where(ConceptImage.concept_id.in_(select(sub.c.id)))
        .group_by(ConceptImage.concept_id)
    ).all())
    return ordered(session, f, [
        Candidate((int(cid), str(term).strip()), int(cid), cid not in older, int(older.get(cid, 0)))
        for cid, term in session.exec(query).all()
    ])


# --- Lemmas -------------------------------------------------------------------------------------


def lemma_states(session: Session, f: CardsFilter, *, refresh: set | None = None) -> dict[tuple[int, str], LemmaState]:
    """(concept_id, language) -> the state of that lemma against the newest model, for every
    matching concept and language in play, narrowed by the model filter (``made_by``). With an
    entry kind filter only existing lemmas count (a missing one has no kind)."""
    newest, sel = current_model("text"), made_by(f)
    langs = lemma_languages(session, f)
    has_any = exists().where(LemmaVersion.lemma_id == Lemma.id)
    has_newest = exists().where(LemmaVersion.lemma_id == Lemma.id, LemmaVersion.model == newest)
    conditions = lemma_versions(session, f)
    # What the newest model made but is made again: under a prompt filter the matching versions,
    # with ``stale_prompts`` those whose instructions are not today's.
    again = conditions or stale_lemma_versions(session, f)
    stmt = select(
        Lemma.concept_id,
        func.lower(Lemma.language_code),
        case((has_newest, 2), (has_any, 1), else_=0),
        target_prompt_matches(again) if again else literal(False),
    ).where(*lemma_clauses(f), func.lower(Lemma.language_code).in_(langs))
    if f.prompt_status:
        stmt = stmt.where(exists().where(LemmaVersion.lemma_id == Lemma.id, *conditions))
    elif sel and sel != MISSING:
        stmt = stmt.where(exists().where(LemmaVersion.lemma_id == Lemma.id, LemmaVersion.model == sel))
    rank = {2: "current", 1: "older", 0: "human"}
    order = ("current", "older", "human")
    states: dict[tuple[int, str], LemmaState] = {}
    for concept_id, lang, score, matched in session.exec(stmt).all():
        key = (int(concept_id), str(lang))
        if matched and refresh is not None:
            refresh.add(key)
        state = rank[int(score)]
        # Several lemmas of one pair (cards without a topic): the most made one counts.
        if key not in states or order.index(state) < order.index(states[key]):
            states[key] = state
    if not f.prompt_status and not f.entry_kinds and sel in (None, MISSING):
        # With ``user_languages``: only where a user of the language has one of the concept's topics.
        has = topic_users(session, f.topic_ids) if f.user_languages else None
        for cid in session.exec(concept_ids_query(f)).scalars():
            for lang in langs:
                if has is None or has.of_language(int(cid), lang) > 0:
                    states.setdefault((int(cid), lang), "missing")
    if sel == MISSING:
        states = {key: state for key, state in states.items() if state == "missing"}
    return states


def typed_to_make(session: Session, f: CardsFilter) -> set[tuple[int, str]]:
    """(concept_id, language) of the lemmas typed by hand (no version) that an admin's manual run
    (``stale_prompts``) makes again in place: id, progress and audio stay. Never a learner's own
    card, and never by the nightly jobs. Empty under a model or prompt filter (no model made
    them)."""
    if not f.stale_prompts or f.prompt_status or made_by(f):
        return set()
    lang = func.lower(Lemma.language_code)
    return {
        (int(cid), str(code))
        for cid, code in session.exec(
            select(Lemma.concept_id, lang)
            .join(Concept, Concept.id == Lemma.concept_id)
            .where(*lemma_clauses(f), lang.in_(lemma_languages(session, f)))
            .where(~exists().where(LemmaVersion.lemma_id == Lemma.id), ~learner_concept_clause())
        ).all()
    }


def to_make(state: str) -> bool:
    """Whether the newest model makes this: what it hasn't made yet. What a person typed stays."""
    return state in ("missing", "older")


def _lemma_model_ranks(session: Session, f: CardsFilter) -> dict[tuple[int, str], int]:
    """(concept_id, language) -> the newest model its lemma has, as its place in model_order."""
    lang = func.lower(Lemma.language_code)
    return {
        (int(cid), str(code)): int(rank)
        for cid, code, rank in session.exec(
            select(Lemma.concept_id, lang, func.min(model_rank(LemmaVersion.model, model_order("text"))))
            .join(LemmaVersion, LemmaVersion.lemma_id == Lemma.id)
            .where(*lemma_clauses(f), lang.in_(lemma_languages(session, f)))
            .group_by(Lemma.concept_id, lang)
        ).all()
    }


def lemma_candidates(session: Session, f: CardsFilter) -> list[tuple[int, str]]:
    """(concept_id, language); with ``user_languages`` (the nightly jobs) only in languages some
    user speaks or learns."""
    has = topic_users(session, f.topic_ids)
    refresh: set = set()
    typed = typed_to_make(session, f)
    pairs = [
        (key, state) for key, state in lemma_states(session, f, refresh=refresh).items()
        if (to_make(state) or key in refresh or (state == "human" and key in typed))
        and (has.of_language(*key) > 0 or not f.user_languages)
    ]
    ranks = _lemma_model_ranks(session, f) if any(s == "older" for _k, s in pairs) else {}
    speakers = language_speakers(session)
    topics = topic_order(session, f, [cid for (cid, _lang), _state in pairs])
    # What the nightly job makes too comes first, in its order; then what only a manual run makes
    # again (the model's own work with other instructions, a lemma typed by hand). Languages some
    # user has before the others, in both.
    parts: dict[tuple[bool, bool], list[Candidate]] = defaultdict(list)
    for (cid, lang), state in pairs:
        users = has.of_language(cid, lang)
        parts[(users <= 0, not to_make(state))].append(Candidate(
            (cid, lang), cid, state == "missing", ranks.get((cid, lang), 0), users, speakers.get(lang, 0), lang,
        ))
    return [item for part in sorted(parts) for item in ordered(session, f, parts[part], topics)]


# --- Cards: grammar breakdowns ------------------------------------------------------------------


def _filtered_lemmas(session: Session, f: CardsFilter) -> list[tuple[int, int, str, bool]]:
    """(lemma_id, concept_id, language, the newest model wrote its text) of the lemmas in play."""
    langs = lemma_languages(session, f)
    return [
        (int(lid), int(cid), str(lang), bool(newest))
        for lid, cid, lang, newest in session.exec(
            select(Lemma.id, Lemma.concept_id, func.lower(Lemma.language_code), newest_text_clause())
            .where(*lemma_clauses(f), func.lower(Lemma.language_code).in_(langs))
        ).all()
    ]


def _concepts_by_native(session: Session, f: CardsFilter, natives: list[str]) -> dict[str, set[int]]:
    """Explanation language -> the concepts under the filters that have a lemma in it: only
    those get notes in it."""
    lang_col = func.lower(Lemma.language_code)
    out: dict[str, set[int]] = defaultdict(set)
    for lang, cid in session.exec(
        select(lang_col, Lemma.concept_id).where(Lemma.concept_id.in_(concept_ids_query(f)), lang_col.in_(natives))
    ).all():
        out[str(lang)].add(int(cid))
    return out


def _bits(concept_ids: Iterable[int], place: dict[int, int]) -> int:
    """The concepts as a bitmap (every language is counted against every other: set lookups
    would be far slower)."""
    out = bytearray(len(place) // 8 + 1)
    for cid in concept_ids:
        i = place.get(cid)
        if i is not None:
            out[i >> 3] |= 1 << (i & 7)
    return int.from_bytes(out, "little")


def _cards_per_pair(session: Session, f: CardsFilter, natives: list[str]) -> dict[tuple[str, str], dict[bool, int]]:
    """(lemma language, native) -> its lemmas whose concept has one in both languages, by whether
    the newest model wrote the text; pairs without any left out."""
    concepts: dict[tuple[str, bool], Counter[int]] = defaultdict(Counter)
    for _lemma_id, cid, lang, newest in _filtered_lemmas(session, f):
        concepts[(lang, newest)][cid] += 1
    place = {cid: i for i, cid in enumerate({cid for counted in concepts.values() for cid in counted})}
    explained = {native: _bits(cids, place) for native, cids in _concepts_by_native(session, f, natives).items()}
    out: dict[tuple[str, str], dict[bool, int]] = defaultdict(lambda: {True: 0, False: 0})
    for (lang, newest), counted in concepts.items():
        # A concept with n lemmas in the language is in the first n bitmaps.
        layers = [
            _bits((cid for cid, n in counted.items() if n > layer), place) for layer in range(max(counted.values()))
        ]
        for native, mask in explained.items():
            n = sum((bits & mask).bit_count() for bits in layers)
            if n:
                out[(lang, native)][newest] += n
    return out


def _shown_notes(session: Session, f: CardsFilter, natives: list[str], langs: list[str]):
    """Per (lemma, native) with notes a card shows: the shown model's rank, and whether the
    newest model wrote the lemma's text."""
    order = model_order("text")
    lang_col = func.lower(Lemma.language_code)
    native_col = func.lower(GrammarBreakdown.explanation_language_code)
    stale = stale_breakdown(session, f)
    return (
        select(
            lang_col.label("lang"),
            native_col.label("native"),
            GrammarBreakdown.lemma_id.label("lemma_id"),
            func.min(model_rank(GrammarBreakdown.model, order)).label("rank"),
            func.max(case((newest_text_clause(), 1), else_=0)).label("newest"),
            # The newest model's notes, not made with today's instructions (``stale_prompts``).
            (literal(0) if stale is None else func.max(
                case((and_(GrammarBreakdown.model == current_model("text"), stale), 1), else_=0)
            )).label("stale"),
        )
        .join(Lemma, Lemma.id == GrammarBreakdown.lemma_id)
        .where(*lemma_clauses(f), lang_col.in_(langs), native_col.in_(natives), native_col != lang_col)
        .where(visible_breakdown_clause(), both_lemmas_clause(native_col), *breakdown_prompt(session, f))
        .group_by(lang_col, native_col, GrammarBreakdown.lemma_id)
    )


def _ranks(f: CardsFilter) -> tuple[list[str], int | None, int | None]:
    """The model order, the newest model's place in it, and the filtered model's (None: none)."""
    order = model_order("text")
    newest, sel = current_model("text"), made_by(f)
    pos = {m: i for i, m in enumerate(order)}
    return order, pos.get(newest), (pos.get(sel, -1) if sel and sel != MISSING else None)


def _wanted(
    sel: str | None, sel_rank: int | None, rank: int | None, newest_rank: int | None, stale: bool = False,
) -> bool:
    """Whether a pair whose shown notes have ``rank`` (None: none) is in the model filter and the
    newest model makes it; its own notes only when ``stale`` (not today's instructions)."""
    if rank == newest_rank and rank is not None:
        return stale and (sel is None or sel_rank == rank)
    if sel is None:
        return True
    if sel == MISSING:
        return rank is None
    return rank is not None and rank == sel_rank


def breakdown_candidates(
    session: Session, f: CardsFilter, limit: int | None = None, *, lemma_ids: set[int] | None = None,
) -> list[tuple[int, str, str]]:
    """(lemma_id, lemma language, explanation language), in the order to make them; with
    ``user_languages`` (the nightly jobs) only for language pairs some user has, else those first
    and then the others. Only concepts with a lemma in both languages, and only lemmas whose text
    the newest model wrote (else its notes would not be shown: make the lemma first).

    In both parts what the nightly job would make comes first, then what only a manual run makes
    again (the newest model's own notes with other instructions). ``limit``: at most that many
    (every lemma in every explanation language is far more than a run makes, so what no user has is
    listed pair by pair, only as far as needed). ``lemma_ids``: only those lemmas."""
    sel = made_by(f)
    _order, newest_rank, sel_rank = _ranks(f)
    natives = native_languages(session, f)
    lemmas = [row for row in _filtered_lemmas(session, f) if row[3] and (lemma_ids is None or row[0] in lemma_ids)]
    shown: dict[tuple[int, str], int] = {}
    stale: set[tuple[int, str]] = set()  # the newest model's notes, not today's instructions
    for _lang, native, lemma_id, rank, _newest, is_stale in session.exec(
        _shown_notes(session, f, natives, lemma_languages(session, f))
    ).all():
        shown[(int(lemma_id), str(native))] = int(rank)
        if is_stale:
            stale.add((int(lemma_id), str(native)))
    explained = _concepts_by_native(session, f, natives)
    has = topic_users(session, f.topic_ids)
    groups = once(("variant_groups",), lambda: variant_groups(session))
    speakers = language_speakers(session)
    topics = topic_order(session, f, [cid for _lid, cid, _lang, _nw in lemmas])
    langs = sorted({lang for _lid, _cid, lang, _nw in lemmas})
    pairs = [(lang, native) for lang in langs for native in natives if pair_allowed(native, lang, groups)]
    reach = {pair: pair_reach(speakers.get(pair[0], 0), speakers.get(pair[1], 0)) for pair in pairs}

    def candidate(row: tuple[int, int, str, bool], native: str, *, used: bool, again: bool) -> Candidate | None:
        """The card, when it is to be made: on a topic the pair's users have or not (``used``), and
        the newest model's own notes or not (``again``)."""
        lemma_id, cid, lang, _newest = row
        rank = shown.get((lemma_id, native))
        if (rank is not None and rank == newest_rank) != again or cid not in explained.get(native, ()):
            return None
        if f.prompt_status:
            if not again or (sel and rank != sel_rank):
                return None
        elif not _wanted(sel, sel_rank, rank, newest_rank, (lemma_id, native) in stale):
            return None
        users = has.of_pair(cid, lang, native)
        if (users > 0) != used:
            return None
        size, learning_speakers = reach[(lang, native)]
        return Candidate(
            (lemma_id, lang, native), cid, rank is None, rank or 0, users, size, f"{lang}:{native}", learning_speakers,
        )

    def listed(rows, natives_of, *, used: bool, again: bool) -> list[tuple]:
        made = (candidate(row, native, used=used, again=again) for row in rows for native in natives_of(row[2]))
        return ordered(session, f, [c for c in made if c is not None], topics)

    with_users: dict[str, list[str]] = defaultdict(list)
    for lang, native in pairs:
        if (lang, native) in has.pairs:
            with_users[lang].append(native)
    # The newest model's own notes are made again only when some are asked for.
    passes = (False, True) if stale or f.prompt_status else (False,)
    items = [
        item for again in passes
        for item in listed(lemmas, lambda lang: with_users.get(lang, []), used=True, again=again)
    ]
    if f.user_languages:
        return items[:limit]
    # What no user has, in ``ordered``'s order without listing all of it: a level's pairs from the
    # most speakers down, pairs with as many together (they take turns).
    by_level: dict[tuple, dict[str, list[tuple[int, int, str, bool]]]] = defaultdict(lambda: defaultdict(list))
    for row in lemmas:
        by_level[topics.get(row[1], NO_TOPIC)][row[2]].append(row)
    ranked = sorted(pairs, key=lambda pair: reach[pair], reverse=True)
    tied = [list(group) for _reach, group in groupby(ranked, key=lambda pair: reach[pair])]
    for again in passes:
        for level in sorted(by_level):
            for group in tied:
                if limit is not None and len(items) >= limit:
                    return items[:limit]
                natives_of: dict[str, list[str]] = defaultdict(list)
                for lang, native in group:
                    natives_of[lang].append(native)
                rows = [row for lang in natives_of for row in by_level[level].get(lang, ())]
                if rows:
                    items += listed(rows, lambda lang, of=natives_of: of[lang], used=False, again=again)
    return items[:limit]


def count_breakdown_pairs(session: Session, f: CardsFilter) -> dict[tuple[str, str], dict[str, int]]:
    """(lemma language, native) -> {"total", "current", "older", "to_make"}, counting only the notes
    a card shows, narrowed by the model filter, of concepts with a lemma in both languages (a pair
    without any is left out). ``to_make`` leaves out lemmas only an older model
    wrote: notes made now would not be shown. With ``user_languages`` a pair counts only the
    cards on topics some user with that pair has."""
    if not f.user_languages:
        return _count_breakdown_pairs(session, f)
    # Pairs whose users have the same topics are counted together, on those topics.
    langs, natives = set(lemma_languages(session, f)), set(native_languages(session, f))
    by_topics: dict[tuple[int, ...], list[tuple[str, str]]] = defaultdict(list)
    for (lang, native), followed in topic_users(session).pairs.items():
        mine = tuple(sorted(t for t in followed if not f.topic_ids or t in f.topic_ids))
        if mine and lang in langs and native in natives:
            by_topics[mine].append((lang, native))
    out: dict[tuple[str, str], dict[str, int]] = {}
    for mine, pairs in by_topics.items():
        counted = _count_breakdown_pairs(session, replace(
            f, topic_ids=mine, languages=tuple(sorted({p[0] for p in pairs})), natives=tuple(sorted({p[1] for p in pairs})),
        ))
        out.update({pair: cell for pair, cell in counted.items() if pair in pairs})
    return out


def _count_breakdown_pairs(session: Session, f: CardsFilter) -> dict[tuple[str, str], dict[str, int]]:
    natives = native_languages(session, f)
    langs = lemma_languages(session, f)
    sel = made_by(f)
    _order, newest_rank, sel_rank = _ranks(f)
    cards = _cards_per_pair(session, f, natives)
    per_pair = _shown_notes(session, f, natives, langs).subquery()
    noted: dict[tuple[str, str], list[tuple[bool, int, int]]] = defaultdict(list)
    # (lemma language, native) -> the newest model's notes made again for their instructions.
    stale: dict[tuple[str, str], int] = defaultdict(int)
    for lang, native, newest, rank, is_stale, n in session.exec(
        select(
            per_pair.c.lang, per_pair.c.native, per_pair.c.newest, per_pair.c.rank, per_pair.c.stale, func.count(),
        ).group_by(per_pair.c.lang, per_pair.c.native, per_pair.c.newest, per_pair.c.rank, per_pair.c.stale)
    ).all():
        noted[(str(lang), str(native))].append((bool(newest), int(rank), int(n)))
        if newest and is_stale and rank == newest_rank and _wanted(sel, sel_rank, int(rank), newest_rank, True):
            stale[(str(lang), str(native))] += int(n)
    out: dict[tuple[str, str], dict[str, int]] = {}
    groups = once(("variant_groups",), lambda: variant_groups(session))
    for (lang, native), counts in cards.items():
        if not pair_allowed(native, lang, groups):
            continue
        rows = noted.get((lang, native), [])
        if f.prompt_status:
            matches = [(nw, r, n) for nw, r, n in rows if not sel or r == sel_rank]
            total = sum(n for _, _, n in matches)
            if total:
                current = sum(n for _, r, n in matches if r == newest_rank)
                out[(lang, native)] = {
                    "total": total, "current": current, "older": total - current,
                    "to_make": sum(n for nw, r, n in matches if nw and r == newest_rank),
                }
            continue
        makeable = counts[True] - sum(n for newest, _r, n in rows if newest)
        if sel is None:
            total = counts[True] + counts[False]
            current = sum(n for _nw, r, n in rows if r == newest_rank)
            older = sum(n for _nw, r, n in rows if r != newest_rank)
        elif sel == MISSING:
            total, current, older = counts[True] + counts[False] - sum(n for *_x, n in rows), 0, 0
        else:
            total = sum(n for _nw, r, n in rows if r == sel_rank)
            current = total if sel_rank == newest_rank else 0
            older = total - current
        to_make = sum(
            n for newest, r, n in rows if newest and _wanted(sel, sel_rank, r, newest_rank)
        ) + (makeable if sel in (None, MISSING) else 0) + stale[(lang, native)]
        out[(lang, native)] = {"total": total, "current": current, "older": older, "to_make": to_make}
    return out


def count_breakdown_candidates(cell: dict[str, int]) -> int:
    """How many of a pair's cards the generate button makes."""
    return cell["to_make"]


def candidates_for(session: Session, kind: JobKind, f: CardsFilter, limit: int | None = None) -> list[tuple]:
    """The work list of the nightly jobs and of the generate buttons, at most ``limit`` of it."""
    if kind == "image":
        return image_candidates(session, f)[:limit]
    if kind == "lemma":
        return lemma_candidates(session, f)[:limit]
    return breakdown_candidates(session, f, limit)


def work_for(session: Session, kind: JobKind, f: CardsFilter, max_items: int) -> tuple[list[tuple], int]:
    """A run's items (the first ``max_items``) and how many there are to make in all."""
    if kind == "breakdown":  # counted without listing them
        total = sum(cell["to_make"] for cell in count_breakdown_pairs(session, f).values())
        return (breakdown_candidates(session, f, max_items) if total else []), total
    items = candidates_for(session, kind, f)
    return items[:max_items], len(items)


def still_to_make(session: Session, kind: JobKind, f: CardsFilter, items: list[tuple]) -> set[tuple]:
    """Those of ``items`` that are still to make under the filters."""
    if kind == "breakdown":
        return set(breakdown_candidates(session, f, lemma_ids={int(item[0]) for item in items})) & set(items)
    return set(candidates_for(session, kind, f)) & set(items)
