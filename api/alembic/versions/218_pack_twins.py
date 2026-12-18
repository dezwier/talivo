"""No word twice in the A1 packs: 17 twins go, 17 new A1 words take their places.

A twin is a second card of the same English word that says the same thing (the rule of
app/services/concept_service/pack_twins.py: the same translation in at least 80% of the
languages both have, else the same word type): "first" as a determiner and as a number (pirmas
twice in A1.3), "day" in A1.1 and A1.3, "festival" twice in A1.9. Of each pair the card with
more translations stays (the earlier one when even); the other goes:

- whoever learned it keeps the progress, moved to the card that stays (where they have no card
  of that word in that language and script yet; else theirs on the staying card wins),
- a deck of someone's own that holds it gets the staying card instead,
- then the card and everything made for it (lemmas, scripts, breakdowns, audio rows, images rows)
  are deleted. Image and audio files stay in storage, unused.

Its slot (pack, position, topic group) takes a new A1 word that no pack has, so every pack keeps
100. The new words have no translations, breakdowns or images yet: the nightly vocab_lemma and
vocab_breakdown jobs make them (public packs and A1 first); images are made from the admin Cards
tab.

Cards are found by id, as on production (and staging, its copy). A database whose packs do not
hold them where expected (a new one, a local one) is left as it is.

The downgrade changes nothing: the deleted cards cannot come back.

Revision ID: 218_pack_twins
Revises: 217_drop_replaced_catalogs
"""

from datetime import datetime

import sqlalchemy as sa

from alembic import op

revision = "218_pack_twins"
down_revision = "217_drop_replaced_catalogs"
branch_labels = None
depends_on = None

# (card that goes, card that stays, its pack, its position): the slot the new word takes.
TWINS = [
    (51553, 51118, "A1.3", 95),  # first (number); stays: first (determiner), same pack
    (52212, 50897, "A1.3", 47),  # year; stays in A1.2
    (51718, 51120, "A1.3", 58),  # long (time); stays: long (length) in A1.2
    (51450, 50898, "A1.3", 61),  # day; stays in A1.1
    (50735, 51791, "A1.3", 68),  # night; stays in A1.1
    (53074, 50979, "A1.8", 7),  # remember (a fact); stays: remember (the past)
    (52649, 51564, "A1.8", 11),  # forget (to do); stays: forget (a fact)
    (51874, 51875, "A1.8", 34),  # partner (in an activity); stays: partner (in love)
    (52241, 51283, "A1.8", 43),  # again; stays in A1.2
    (53275, 52057, "A1.8", 52),  # teach (somebody); stays: teach (at a school)
    (51622, 51621, "A1.8", 100),  # healthy (in good health); stays: healthy (good for you)
    (51540, 51539, "A1.9", 100),  # festival (of music); stays: festival (a celebration)
    (52674, 50927, "A1.5", 42),  # give (provide); stays in A1.2
    (52109, 53303, "A1.4", 9),  # toilet (the bowl); stays: toilet (the room) in A1.1
    (52786, 50939, "A1.4", 66),  # keep (in a state); stays in A1.5
    (52043, 50751, "A1.6", 46),  # sun (its light); stays in A1.7
    (52200, 52199, "A1.10", 44),  # work (tasks); stays: work (a job)
]

# The new word in each slot: card that goes -> (term, word type, description, example).
NEW_WORDS = {
    51553: ("sixth", "number", "coming after five others in a series",
            "My flat is on the sixth floor, so I usually take the lift."),
    52212: ("the day after tomorrow", "adverb", "on the day that comes after tomorrow",
            "We cannot meet tomorrow, but the day after tomorrow is fine."),
    51718: ("the day before yesterday", "adverb", "on the day that came before yesterday",
            "I bought these shoes the day before yesterday."),
    51450: ("o'clock", "adverb", "used after a number from one to twelve to say an exact hour",
            "The shop opens at nine o'clock in the morning."),
    50735: ("half past", "adverb", "thirty minutes after an hour",
            "The bus leaves at half past seven."),
    53074: ("find out", "verb", "to learn a fact or a piece of information that you did not know",
            "I need to find out what time the last train leaves."),
    52649: ("realise", "verb", "to notice or understand something that you did not notice or understand before",
            "I did not realise that the shop was closed on Sundays."),
    51874: ("hug", "verb", "to put your arms around somebody and hold them close to show love or friendship",
            "She hugged her grandmother when she arrived at the station."),
    52241: ("grow up", "verb", "to change from being a child to being an adult",
            "I grew up in a small village near the sea."),
    53275: ("classmate", "noun", "a person who is in the same class as you at school",
            "I often do my homework with a classmate after school."),
    51622: ("cough", "noun", "an illness that makes you push air out of your throat with a sudden noise",
            "I have a bad cough, so I am staying at home today."),
    51540: ("New Year", "noun", "the first days of the year, when many people celebrate",
            "We always watch the fireworks with friends at New Year."),
    52674: ("swap", "verb", "to give something to somebody and get something else from them",
            "Do you want to swap seats so that you can sit by the window?"),
    52109: ("pillow", "noun", "a soft thing that you rest your head on in bed",
            "I need a new pillow because this one is too hard."),
    52786: ("pick up", "verb", "to lift something or somebody up from a surface with your hand",
            "Can you pick up the pen from the floor, please?"),
    52043: ("sunny", "adjective", "with a lot of bright light from the sun",
            "It is warm and sunny today, so let's eat outside."),
    52200: ("lunch break", "noun", "the time in the middle of the working day when you stop to eat",
            "I usually go for a short walk during my lunch break."),
}


def _pack_ids(bind) -> dict[str, int]:
    names = sorted({f"{pack} Vocab" for _, _, pack, _ in TWINS})
    rows = bind.execute(
        sa.text(
            "SELECT id, name FROM topic WHERE visibility = 'public' AND word_type = 'words' "
            "AND name IN :names ORDER BY id"
        ).bindparams(sa.bindparam("names", expanding=True)),
        {"names": names},
    ).all()
    found: dict[str, int] = {}
    for topic_id, name in rows:
        found.setdefault(name.split()[0], int(topic_id))
    return found


def _slot(bind, topic_id: int, concept_id: int):
    """(position, group) of a card in a pack, or None."""
    return bind.execute(
        sa.text("SELECT position, group_name FROM concept_topic WHERE topic_id = :t AND concept_id = :c"),
        {"t": topic_id, "c": concept_id},
    ).first()


def _as_expected(bind, packs: dict[str, int]) -> bool:
    """Every card that goes sits where expected, and every card that stays exists."""
    if set(packs) != {pack for _, _, pack, _ in TWINS}:
        return False
    for gone, stays, pack, position in TWINS:
        slot = _slot(bind, packs[pack], gone)
        if slot is None or slot[0] != position:
            return False
        if bind.execute(sa.text("SELECT 1 FROM concept WHERE id = :c"), {"c": stays}).first() is None:
            return False
    return True


def _move_progress(bind, gone: int, stays: int) -> None:
    """Each card of a learner on ``gone`` moves to ``stays`` (same language and script), unless
    they have that one already: then theirs on ``stays`` wins and this one is deleted."""
    cards = bind.execute(
        sa.text(
            "SELECT u.id, u.user_id, u.script_id, l.language_code FROM user_lemma_script u "
            "JOIN lemma l ON l.id = u.lemma_id WHERE l.concept_id = :c ORDER BY u.id"
        ),
        {"c": gone},
    ).all()
    for card_id, user_id, script_id, language in cards:
        target = bind.execute(
            sa.text(
                "SELECT l.id FROM lemma l JOIN lemma_script s ON s.lemma_id = l.id AND s.script_id = :s "
                "WHERE l.concept_id = :c AND l.language_code = :lang ORDER BY l.id"
            ),
            {"s": script_id, "c": stays, "lang": language},
        ).first()
        taken = target is not None and bind.execute(
            sa.text(
                "SELECT 1 FROM user_lemma_script WHERE user_id = :u AND lemma_id = :l AND script_id = :s"
            ),
            {"u": user_id, "l": target[0], "s": script_id},
        ).first() is not None
        if target is not None and not taken:
            bind.execute(
                sa.text("UPDATE user_lemma_script SET lemma_id = :l WHERE id = :id"),
                {"l": target[0], "id": card_id},
            )
        else:
            bind.execute(
                sa.text("UPDATE exercise SET user_lemma_script_id = NULL WHERE user_lemma_script_id = :id"),
                {"id": card_id},
            )
            bind.execute(sa.text("DELETE FROM user_lemma_script WHERE id = :id"), {"id": card_id})


def _move_other_decks(bind, gone: int, stays: int, pack_id: int) -> None:
    """A deck other than the pack that holds ``gone`` gets ``stays`` in its place."""
    decks = bind.execute(
        sa.text("SELECT topic_id FROM concept_topic WHERE concept_id = :c AND topic_id != :p"),
        {"c": gone, "p": pack_id},
    ).all()
    for (topic_id,) in decks:
        has = bind.execute(
            sa.text("SELECT 1 FROM concept_topic WHERE concept_id = :c AND topic_id = :t"),
            {"c": stays, "t": topic_id},
        ).first()
        if has is None:
            bind.execute(
                sa.text("UPDATE concept_topic SET concept_id = :s WHERE concept_id = :c AND topic_id = :t"),
                {"s": stays, "c": gone, "t": topic_id},
            )
        else:
            bind.execute(
                sa.text("DELETE FROM concept_topic WHERE concept_id = :c AND topic_id = :t"),
                {"c": gone, "t": topic_id},
            )


def _delete_card(bind, concept_id: int) -> None:
    lemma_ids = [row[0] for row in bind.execute(sa.text("SELECT id FROM lemma WHERE concept_id = :c"), {"c": concept_id})]
    if lemma_ids:
        lemmas = {"ids": lemma_ids}
        for statement in (
            "DELETE FROM grammar_breakdown WHERE lemma_id IN :ids",
            "DELETE FROM lemma_version WHERE lemma_id IN :ids",
            "DELETE FROM lemma_audio WHERE lemma_id IN :ids",
            "UPDATE content_report SET lemma_source_id = NULL WHERE lemma_source_id IN :ids",
            "UPDATE content_report SET lemma_target_id = NULL WHERE lemma_target_id IN :ids",
            "DELETE FROM lemma_script WHERE lemma_id IN :ids",
            "DELETE FROM lemma_word WHERE lemma_id IN :ids",
            "DELETE FROM user_lemma_script WHERE lemma_id IN :ids",
            "DELETE FROM lemma WHERE id IN :ids",
        ):
            bind.execute(sa.text(statement).bindparams(sa.bindparam("ids", expanding=True)), lemmas)
    for statement in (
        "DELETE FROM concept_topic WHERE concept_id = :c",
        "DELETE FROM user_notification WHERE concept_id = :c",
        "DELETE FROM card_setup_state WHERE concept_id = :c",
        "DELETE FROM concept_image WHERE concept_id = :c",
        "DELETE FROM concept WHERE id = :c",
    ):
        bind.execute(sa.text(statement), {"c": concept_id})


def _add_word(bind, gone: int, pack_id: int, position: int, group) -> int:
    term, word_type, description, example = NEW_WORDS[gone]
    creator = bind.execute(sa.text("SELECT user_id FROM concept WHERE id = :c"), {"c": gone}).scalar()
    new_id = bind.execute(
        sa.text(
            "INSERT INTO concept (term, description, example_sentence, word_type, cefr, user_id, created_at) "
            "VALUES (:term, :description, :example, :word_type, 'A1', :user_id, :now) RETURNING id"
        ),
        {
            "term": term, "description": description, "example": example, "word_type": word_type,
            "user_id": creator, "now": datetime.utcnow(),
        },
    ).scalar_one()
    bind.execute(
        sa.text(
            "INSERT INTO concept_topic (concept_id, topic_id, position, group_name) VALUES (:c, :t, :p, :g)"
        ),
        {"c": new_id, "t": pack_id, "p": position, "g": group},
    )
    return int(new_id)


def clean(bind) -> bool:
    """Remove the twins and fill their slots; False (and nothing changed) when the packs are not
    as expected."""
    packs = _pack_ids(bind)
    if not _as_expected(bind, packs):
        return False
    for gone, stays, pack, position in TWINS:
        pack_id = packs[pack]
        group = _slot(bind, pack_id, gone)[1]
        _move_progress(bind, gone, stays)
        _move_other_decks(bind, gone, stays, pack_id)
        _add_word(bind, gone, pack_id, position, group)
        _delete_card(bind, gone)
    return True


def upgrade() -> None:
    clean(op.get_bind())


def downgrade() -> None:
    """The deleted cards cannot come back; the new words stay."""
