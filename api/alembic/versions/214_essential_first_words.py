"""A1.1 opens with the words you need first: water, eat, drink, I, you, hungry, thirsty.

A1.1 had a whole family tree (son, daughter, wife, husband, mum, dad) and cat and dog first,
while go, come, need, help, understand, this, here, today and the toilet sat in A1.2 and A1.4.
Now its ten groups of ten run from first needs, please and thanks, where and what, numbers and
talking, to people, home and time; cat and dog close it.

29 cards change pack, and every pack keeps 100:
- 27 from A1.2 go to A1.1; the 27 A1.1 cards they replace open A1.2 (family, greetings, body,
  things), before its other 73 in their old order.
- thirsty and the toilet (the room) come from A1.4, where kitchen and wash take their places.
- "how" as in how much / how old comes from A1.3; "how" as in "in what way" takes its place.

Cards are found by id, as on production (and staging, its copy). A database whose packs do not
hold them where expected (a new one, a local one) is left as it is.

The downgrade puts every card back in its old pack, place and group.

Revision ID: 214_essential_first_words
Revises: 213_drop_theory_images
"""

import sqlalchemy as sa

from alembic import op

revision = "214_essential_first_words"
down_revision = "213_drop_theory_images"
branch_labels = None
depends_on = None

PACK_SIZE = 100

# The new A1.1: (concept id, group), in learning order.
NEW_A1_1 = [
    (50711, 'first needs'),  # water (noun)
    (51009, 'first needs'),  # eat (verb)
    (51482, 'first needs'),  # drink (verb)
    (51645, 'first needs'),  # I (pronoun)
    (52218, 'first needs'),  # you (pronoun)
    (51644, 'first needs'),  # hungry (adjective)
    (52090, 'first needs'),  # thirsty (adjective), was A1.4.30
    (50924, 'first needs'),  # want (verb)
    (52215, 'first needs'),  # yes (exclamation)
    (51796, 'first needs'),  # no (exclamation)
    (51903, 'please and thanks'),  # please (exclamation)
    (52073, 'please and thanks'),  # thanks (exclamation)
    (52012, 'please and thanks'),  # sorry (exclamation)
    (51623, 'please and thanks'),  # hello (exclamation)
    (51592, 'please and thanks'),  # goodbye (exclamation)
    (59973, 'please and thanks'),  # not (adverb)
    (50912, 'please and thanks'),  # have (verb)
    (50911, 'please and thanks'),  # be (verb)
    (51559, 'please and thanks'),  # food (noun)
    (50730, 'please and thanks'),  # bread (noun)
    (52182, 'where and what'),  # where (adverb)
    (53303, 'where and what'),  # toilet (noun), was A1.4.8
    (50943, 'where and what'),  # help (verb), was A1.2.73
    (51628, 'where and what'),  # here (adverb), was A1.2.86
    (52084, 'where and what'),  # there (adverb), was A1.2.87
    (52093, 'where and what'),  # this (determiner), was A1.2.93
    (52076, 'where and what'),  # that (determiner), was A1.2.94
    (52178, 'where and what'),  # what (pronoun)
    (51640, 'where and what'),  # how (adverb), was A1.3.1
    (50933, 'where and what'),  # need (verb), was A1.2.74
    (51831, 'numbers 1-10'),  # one (number)
    (52132, 'numbers 1-10'),  # two (number)
    (52096, 'numbers 1-10'),  # three (number)
    (51568, 'numbers 1-10'),  # four (number)
    (51554, 'numbers 1-10'),  # five (number)
    (51991, 'numbers 1-10'),  # six (number)
    (51974, 'numbers 1-10'),  # seven (number)
    (51495, 'numbers 1-10'),  # eight (number)
    (51792, 'numbers 1-10'),  # nine (number)
    (52065, 'numbers 1-10'),  # ten (number)
    (50965, 'talking and understanding'),  # understand (verb), was A1.2.70
    (52020, 'talking and understanding'),  # speak (verb), was A1.2.62
    (50918, 'talking and understanding'),  # know (verb), was A1.2.68
    (51386, 'talking and understanding'),  # can (verb), was A1.2.79
    (50917, 'talking and understanding'),  # go (verb), was A1.2.25
    (50921, 'talking and understanding'),  # come (verb), was A1.2.26
    (51996, 'talking and understanding'),  # sleep (verb)
    (51116, 'talking and understanding'),  # good (adjective)
    (51138, 'talking and understanding'),  # bad (adjective)
    (50949, 'talking and understanding'),  # like (verb)
    (50845, 'people and family'),  # man (noun)
    (50846, 'people and family'),  # woman (noun)
    (50841, 'people and family'),  # child (noun)
    (50840, 'people and family'),  # friend (noun)
    (50910, 'people and family'),  # name (noun)
    (50839, 'people and family'),  # family (noun)
    (50834, 'people and family'),  # mother (noun)
    (50835, 'people and family'),  # father (noun)
    (51619, 'people and family'),  # he (pronoun)
    (51978, 'people and family'),  # she (pronoun)
    (59971, 'I, you, we'),  # it (pronoun)
    (52162, 'I, you, we'),  # we (pronoun)
    (59972, 'I, you, we'),  # you (pronoun)
    (52086, 'I, you, we'),  # they (pronoun)
    (51776, 'I, you, we'),  # my (determiner), was A1.2.95
    (52219, 'I, you, we'),  # your (determiner), was A1.2.96
    (51294, 'I, you, we'),  # and (conjunction), was A1.2.80
    (51376, 'I, you, we'),  # but (conjunction), was A1.2.82
    (52188, 'I, you, we'),  # who (pronoun)
    (52179, 'I, you, we'),  # when (adverb)
    (50718, 'at home'),  # house (noun)
    (51637, 'at home'),  # home (noun)
    (50769, 'at home'),  # room (noun)
    (50774, 'at home'),  # bed (noun)
    (50748, 'at home'),  # door (noun)
    (51180, 'at home'),  # hot (adjective)
    (51200, 'at home'),  # cold (adjective)
    (51127, 'at home'),  # big (adjective), was A1.2.1
    (51130, 'at home'),  # small (adjective), was A1.2.2
    (50729, 'at home'),  # money (noun)
    (50898, 'time and shopping'),  # day (noun), was A1.2.48
    (51791, 'time and shopping'),  # night (noun), was A1.2.49
    (52106, 'time and shopping'),  # today (adverb), was A1.2.52
    (51806, 'time and shopping'),  # now (adverb), was A1.2.55
    (52112, 'time and shopping'),  # tomorrow (noun), was A1.2.53
    (50983, 'time and shopping'),  # buy (verb), was A1.2.44
    (50958, 'time and shopping'),  # pay (verb), was A1.2.45
    (50984, 'time and shopping'),  # wait (verb), was A1.2.76
    (50967, 'time and shopping'),  # stop (verb), was A1.2.78
    (52190, 'time and shopping'),  # why (adverb)
    (50709, 'animals and things'),  # cat (noun)
    (50710, 'animals and things'),  # dog (noun)
    (50716, 'animals and things'),  # car (noun)
    (50805, 'animals and things'),  # bus (noun)
    (50806, 'animals and things'),  # train (noun)
    (50879, 'animals and things'),  # coffee (noun)
    (50880, 'animals and things'),  # tea (noun)
    (50881, 'animals and things'),  # milk (noun)
    (50876, 'animals and things'),  # egg (noun)
    (50741, 'animals and things'),  # apple (noun)
]

# A1.1 cards that open A1.2, in this order (they keep their groups).
A1_2_FRONT = [
    50843,  # boy
    50844,  # girl
    50842,  # baby
    50712,  # person
    51881,  # people
    51759,  # mum
    51441,  # dad
    50837,  # brother
    50838,  # sister
    50849,  # son
    50850,  # daughter
    50848,  # wife
    50847,  # husband
    51630,  # hi
    51380,  # bye
    51822,  # OK
    50821,  # hand
    50812,  # head
    50813,  # eye
    50737,  # book
    52087,  # thing
    50773,  # table
    50745,  # chair
    50955,  # sit
    50975,  # open
    51427,  # cook
    50950,  # live
]

# Cards that leave A1.2 for A1.1: (concept id, old position, old group), for the downgrade.
FROM_A1_2 = [
    (50943, 73, 'talking and thinking'),  # help
    (51628, 86, 'small words'),  # here
    (52084, 87, 'small words'),  # there
    (52093, 93, 'small words'),  # this
    (52076, 94, 'small words'),  # that
    (50933, 74, 'talking and thinking'),  # need
    (50965, 70, 'talking and thinking'),  # understand
    (52020, 62, 'talking and thinking'),  # speak
    (50918, 68, 'talking and thinking'),  # know
    (51386, 79, 'talking and thinking'),  # can
    (50917, 25, 'moving and doing'),  # go
    (50921, 26, 'moving and doing'),  # come
    (51776, 95, 'my, your, our'),  # my
    (52219, 96, 'my, your, our'),  # your
    (51294, 80, 'small words'),  # and
    (51376, 82, 'small words'),  # but
    (51127, 1, 'describing'),  # big
    (51130, 2, 'describing'),  # small
    (50898, 48, 'time'),  # day
    (51791, 49, 'time'),  # night
    (52106, 52, 'time'),  # today
    (51806, 55, 'time'),  # now
    (52112, 53, 'time'),  # tomorrow
    (50983, 44, 'town and money'),  # buy
    (50958, 45, 'town and money'),  # pay
    (50984, 76, 'talking and thinking'),  # wait
    (50967, 78, 'talking and thinking'),  # stop
]

# One for one: (pack, card that leaves it for A1.1, its old group, A1.1 card that takes its slot).
SWAPS = [
    ('A1.4', 52090, 'drinks', 50770),  # thirsty <-> kitchen
    ('A1.4', 53303, 'house and rooms', 52158),  # toilet <-> wash
    ('A1.3', 51640, 'question words', 51639),  # how <-> how
]

# The old A1.1, (concept id, group) in order, for the downgrade.
OLD_A1_1 = [
    (50709, 'animals and things'),  # cat
    (50710, 'animals and things'),  # dog
    (50737, 'animals and things'),  # book
    (50716, 'animals and things'),  # car
    (50805, 'animals and things'),  # bus
    (50806, 'animals and things'),  # train
    (50729, 'animals and things'),  # money
    (52087, 'animals and things'),  # thing
    (50711, 'food and drink'),  # water
    (50730, 'food and drink'),  # bread
    (50881, 'food and drink'),  # milk
    (50879, 'food and drink'),  # coffee
    (50880, 'food and drink'),  # tea
    (50876, 'food and drink'),  # egg
    (50741, 'food and drink'),  # apple
    (51559, 'food and drink'),  # food
    (51009, 'eating and drinking'),  # eat
    (51482, 'eating and drinking'),  # drink
    (50924, 'eating and drinking'),  # want
    (50949, 'eating and drinking'),  # like
    (51644, 'eating and drinking'),  # hungry
    (51116, 'eating and drinking'),  # good
    (51138, 'eating and drinking'),  # bad
    (51180, 'eating and drinking'),  # hot
    (51200, 'eating and drinking'),  # cold
    (50718, 'at home'),  # house
    (51637, 'at home'),  # home
    (50769, 'at home'),  # room
    (50748, 'at home'),  # door
    (50773, 'at home'),  # table
    (50745, 'at home'),  # chair
    (50774, 'at home'),  # bed
    (50770, 'at home'),  # kitchen
    (51996, 'around the house'),  # sleep
    (50955, 'around the house'),  # sit
    (50975, 'around the house'),  # open
    (51427, 'around the house'),  # cook
    (52158, 'around the house'),  # wash
    (50950, 'around the house'),  # live
    (50845, 'people'),  # man
    (50846, 'people'),  # woman
    (50841, 'people'),  # child
    (50843, 'people'),  # boy
    (50844, 'people'),  # girl
    (50842, 'people'),  # baby
    (50840, 'people'),  # friend
    (50712, 'people'),  # person
    (51881, 'people'),  # people
    (50910, 'people'),  # name
    (50839, 'family'),  # family
    (50834, 'family'),  # mother
    (50835, 'family'),  # father
    (51759, 'family'),  # mum
    (51441, 'family'),  # dad
    (50837, 'family'),  # brother
    (50838, 'family'),  # sister
    (50849, 'family'),  # son
    (50850, 'family'),  # daughter
    (50848, 'family'),  # wife
    (50847, 'family'),  # husband
    (51645, 'I, you, we'),  # I
    (52218, 'I, you, we'),  # you
    (51619, 'I, you, we'),  # he
    (51978, 'I, you, we'),  # she
    (59971, 'I, you, we'),  # it
    (52162, 'I, you, we'),  # we
    (59972, 'I, you, we'),  # you
    (52086, 'I, you, we'),  # they
    (50911, 'to be, to have'),  # be
    (50912, 'to be, to have'),  # have
    (52215, 'to be, to have'),  # yes
    (51796, 'to be, to have'),  # no
    (59973, 'to be, to have'),  # not
    (51623, 'greetings'),  # hello
    (51630, 'greetings'),  # hi
    (51592, 'greetings'),  # goodbye
    (51380, 'greetings'),  # bye
    (51903, 'greetings'),  # please
    (52073, 'greetings'),  # thanks
    (52012, 'greetings'),  # sorry
    (51822, 'greetings'),  # OK
    (51831, 'numbers 1-10'),  # one
    (52132, 'numbers 1-10'),  # two
    (52096, 'numbers 1-10'),  # three
    (51568, 'numbers 1-10'),  # four
    (51554, 'numbers 1-10'),  # five
    (51991, 'numbers 1-10'),  # six
    (51974, 'numbers 1-10'),  # seven
    (51495, 'numbers 1-10'),  # eight
    (51792, 'numbers 1-10'),  # nine
    (52065, 'numbers 1-10'),  # ten
    (50821, 'body'),  # hand
    (50812, 'body'),  # head
    (50813, 'body'),  # eye
    (52178, 'question words'),  # what
    (52188, 'question words'),  # who
    (52182, 'question words'),  # where
    (52179, 'question words'),  # when
    (52190, 'question words'),  # why
    (51639, 'question words'),  # how
]


def _pack_ids(bind) -> dict[str, int]:
    rows = bind.execute(
        sa.text(
            "SELECT id, name FROM topic WHERE visibility = 'public' AND word_type = 'words' "
            "AND name IN ('A1.1 Vocab', 'A1.2 Vocab', 'A1.3 Vocab', 'A1.4 Vocab') ORDER BY id"
        )
    ).all()
    found: dict[str, int] = {}
    for topic_id, name in rows:
        found.setdefault(name.split()[0], int(topic_id))
    return found


def _cards(bind, topic_id: int) -> list[int]:
    """Concept ids of a pack in their order."""
    rows = bind.execute(
        sa.text(
            "SELECT concept_id FROM concept_topic WHERE topic_id = :t "
            "ORDER BY (position IS NULL), position, concept_id"
        ),
        {"t": topic_id},
    ).all()
    return [int(row[0]) for row in rows]


def _position(bind, topic_id: int, concept_id: int) -> int:
    return bind.execute(
        sa.text("SELECT position FROM concept_topic WHERE topic_id = :t AND concept_id = :c"),
        {"t": topic_id, "c": concept_id},
    ).scalar_one()


def _set(bind, concept_id: int, old_topic: int, topic: int, position: int, group=None) -> None:
    """Move a card (or keep it) and give it its place; ``group`` None keeps its group."""
    params = {"c": concept_id, "old": old_topic, "t": topic, "p": position}
    group_sql = ""
    if group is not None:
        group_sql = ", group_name = :g"
        params["g"] = group
    bind.execute(
        sa.text(
            f"UPDATE concept_topic SET topic_id = :t, position = :p{group_sql} "
            "WHERE topic_id = :old AND concept_id = :c"
        ),
        params,
    )


def _as_expected(packs: dict[str, list[int]]) -> bool:
    """Four packs of 100, no card in two of them."""
    cards = [concept_id for pack in packs.values() for concept_id in pack]
    return set(packs) == {"A1.1", "A1.2", "A1.3", "A1.4"} and all(
        len(pack) == PACK_SIZE for pack in packs.values()
    ) and len(set(cards)) == len(cards)


def reorder(bind) -> bool:
    """Apply the new order; False (and nothing changed) when the packs are not as expected."""
    ids = _pack_ids(bind)
    packs = {pack: _cards(bind, topic_id) for pack, topic_id in ids.items()}
    if not _as_expected(packs):
        return False
    from_a1_2 = [concept_id for concept_id, *_ in FROM_A1_2]
    old_a1_1 = [concept_id for concept_id, _ in OLD_A1_1]
    if packs["A1.1"] != old_a1_1 or not set(from_a1_2) <= set(packs["A1.2"]):
        return False
    if not all(out_id in packs[pack] for pack, out_id, _, _ in SWAPS):
        return False

    # The slots the swapped cards leave, then who comes from where, then every new place.
    slots = {out_id: _position(bind, ids[pack], out_id) for pack, out_id, _, _ in SWAPS}
    source = {concept_id: "A1.1" for concept_id in old_a1_1}
    source.update({concept_id: "A1.2" for concept_id in from_a1_2})
    source.update({out_id: pack for pack, out_id, _, _ in SWAPS})
    for position, (concept_id, group) in enumerate(NEW_A1_1, start=1):
        _set(bind, concept_id, ids[source[concept_id]], ids["A1.1"], position, group)
    a1_2 = A1_2_FRONT + [c for c in packs["A1.2"] if c not in set(from_a1_2)]
    for position, concept_id in enumerate(a1_2, start=1):
        _set(bind, concept_id, ids[source.get(concept_id, "A1.2")], ids["A1.2"], position)
    for pack, out_id, _, in_id in SWAPS:
        _set(bind, in_id, ids["A1.1"], ids[pack], slots[out_id])
    return True


def restore(bind) -> bool:
    """Put every card back in its old pack, place and group; False when the packs are not as left."""
    ids = _pack_ids(bind)
    packs = {pack: _cards(bind, topic_id) for pack, topic_id in ids.items()}
    if not _as_expected(packs):
        return False
    if packs["A1.1"] != [concept_id for concept_id, _ in NEW_A1_1]:
        return False
    if packs["A1.2"][: len(A1_2_FRONT)] != A1_2_FRONT:
        return False

    swapped_in = {in_id: (pack, out_id, group) for pack, out_id, group, in_id in SWAPS}
    swapped_out = {out_id: (pack, group) for pack, out_id, group, _ in SWAPS}
    for pack, out_id, _, in_id in SWAPS:
        position = _position(bind, ids[pack], in_id)
        _set(bind, out_id, ids["A1.1"], ids[pack], position, swapped_out[out_id][1])
    for position, (concept_id, group) in enumerate(OLD_A1_1, start=1):
        if concept_id in swapped_in:
            old_pack = swapped_in[concept_id][0]
        elif concept_id in A1_2_FRONT:
            old_pack = "A1.2"
        else:
            old_pack = "A1.1"
        _set(bind, concept_id, ids[old_pack], ids["A1.1"], position, group)
    # A1.2: its 73 in their order, with the 27 back at their old places.
    a1_2 = [c for c in packs["A1.2"] if c not in set(A1_2_FRONT)]
    for concept_id, position, _ in sorted(FROM_A1_2, key=lambda card: card[1]):
        a1_2.insert(position - 1, concept_id)
    groups = {concept_id: group for concept_id, _, group in FROM_A1_2}
    for position, concept_id in enumerate(a1_2, start=1):
        old_pack = "A1.1" if concept_id in groups else "A1.2"
        _set(bind, concept_id, ids[old_pack], ids["A1.2"], position, groups.get(concept_id))
    return True


def upgrade() -> None:
    if not reorder(op.get_bind()):
        print("214_essential_first_words: A1.1-A1.4 are not as expected; left as they are")


def downgrade() -> None:
    if not restore(op.get_bind()):
        print("214_essential_first_words: A1.1-A1.4 are not as left; left as they are")
