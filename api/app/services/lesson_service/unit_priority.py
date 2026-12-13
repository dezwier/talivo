"""Which cards a lesson takes first when more are eligible than it has room for."""

from __future__ import annotations

import random
from typing import Optional, Set

_NO_PACK_KEY = 2**62  # after every card that has a place in a pack


def _prioritize_units_by_script_order_slice(
    learning_units: list[dict],
    max_n: int,
    script_learning_order_by_id: dict[int, int],
    pack_key_by_concept: Optional[dict[int, int]] = None,
) -> list[dict]:
    """Pick up to max_n units: lower script learning_order first; within a bucket the cards
    of vocab packs in pack order, then the rest at random."""
    pack_key_by_concept = pack_key_by_concept or {}
    fallback_learning_order = 2_147_483_647
    units_by_learning_order: dict[int, list[dict]] = {}
    for unit in learning_units:
        script_id = unit["script"].id
        learning_order = script_learning_order_by_id.get(script_id, fallback_learning_order)
        units_by_learning_order.setdefault(learning_order, []).append(unit)

    prioritized_units: list[dict] = []
    for learning_order in sorted(units_by_learning_order):
        group = units_by_learning_order[learning_order]
        random.shuffle(group)
        # Stable sort: placed cards first by their place, the shuffled rest after them.
        group.sort(key=lambda unit: pack_key_by_concept.get(unit["lemma"].concept_id, _NO_PACK_KEY))
        remaining = max_n - len(prioritized_units)
        if remaining <= 0:
            break
        prioritized_units.extend(group[:remaining])

    return prioritized_units


def _prioritize_learning_units_by_script_order(
    learning_units: list[dict],
    max_n: int,
    script_learning_order_by_id: dict[int, int],
    preferred_concept_ids: Optional[Set[int]] = None,
    pack_key_by_concept: Optional[dict[int, int]] = None,
) -> list[dict]:
    """
    Prioritize lemma-script units by script learning order (per language).

    When preferred_concept_ids is set, units for those concepts are chosen before
    the rest (e.g. studied in another language). Lower learning_order buckets are
    selected first within each tier, with randomness within each bucket.
    """
    if preferred_concept_ids:
        preferred_units = [
            unit
            for unit in learning_units
            if unit["lemma"].concept_id in preferred_concept_ids
        ]
        other_units = [
            unit
            for unit in learning_units
            if unit["lemma"].concept_id not in preferred_concept_ids
        ]
        selected = _prioritize_units_by_script_order_slice(
            preferred_units,
            max_n,
            script_learning_order_by_id,
            pack_key_by_concept,
        )
        remaining = max_n - len(selected)
        if remaining > 0:
            selected.extend(
                _prioritize_units_by_script_order_slice(
                    other_units,
                    remaining,
                    script_learning_order_by_id,
                    pack_key_by_concept,
                )
            )
        return selected

    return _prioritize_units_by_script_order_slice(
        learning_units,
        max_n,
        script_learning_order_by_id,
        pack_key_by_concept,
    )
