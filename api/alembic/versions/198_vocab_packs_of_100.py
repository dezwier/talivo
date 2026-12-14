"""Vocab packs hold 100 cards instead of 200: every pack becomes two.

``A1.3 Vocab`` (200 cards) becomes ``A1.5 Vocab`` and ``A1.6 Vocab`` (100 each): pack k of a
level turns into packs 2k-1 and 2k. The old deck keeps its id and the first 100 cards; a new
deck, a copy of it, takes the rest. Whoever follows, likes or owns the old deck does the same
with the new one, so nobody loses cards.

The cut falls between topic groups: ``_GROUP_ORDER`` lists each pack's groups in their new
order, picked so that the first groups hold exactly 100 cards and related ones share a pack
(two packs have no such cut: there one group runs across it). A group keeps its inner order.
Groups this list does not know (and cards without one) come last, in their old order. A pack
that holds more than 200 cards leaves the surplus in its second half.

A1.1 now opens with cat and dog.

The downgrade joins each pair again (the second pack's cards after the first's); the old
order of the groups is not restored.

Revision ID: 198_vocab_packs_of_100
Revises: 197_lemma_audio
"""

import re

import sqlalchemy as sa

from alembic import op

revision = "198_vocab_packs_of_100"
down_revision = "197_lemma_audio"
branch_labels = None
depends_on = None

PACK_SIZE = 100
_PACK_NAME = re.compile(r"^(A1|A2|B1|B2|C1|C2)\.(\d+)\s+Vocab$", re.IGNORECASE)

# Words that open a pack, whatever their group's order.
_FIRST_TERMS = {"A1.1": ("cat", "dog")}

# Old pack -> its groups, in their new order.
_GROUP_ORDER = {'A1.1': ['animals and things',
          'food and drink',
          'eating and drinking',
          'at home',
          'around the house',
          'people',
          'family',
          'I, you, we',
          'to be, to have',
          'greetings',
          'numbers 1-10',
          'body',
          'question words',
          'describing',
          'colours',
          'more describing',
          'moving and doing',
          'town and money',
          'time',
          'talking and thinking',
          'small words',
          'my, your, our'],
 'A1.2': ['question words',
          'people and life stages',
          'family',
          'body parts',
          'greetings and polite phrases',
          'help and support',
          'certainty and probability',
          'linking words',
          'time words 1/2',
          'clock and time of day',
          'days of the week',
          'frequency',
          'numbers 0-20',
          'ordinal numbers',
          'house and rooms',
          'furniture and household objects',
          'cleaning and housework',
          'cooking and kitchen',
          'drinks',
          'colours',
          'shapes and sizes',
          'senses and perception',
          'common actions',
          'communication and speaking',
          'rules and permission',
          'technology and computers',
          'government and politics',
          'roads and traffic',
          'money and payment'],
 'A1.3': ['money and payment',
          'shops and shopping',
          'clothes and accessories',
          'possession and giving',
          'food',
          'eating out',
          'daily routine',
          'illness and medicine',
          'decisions and plans',
          'transport and vehicles',
          'direction and movement',
          'weather',
          'months and seasons',
          'plants and gardens',
          'quality and evaluation',
          'opinions and arguments',
          'other',
          'position and place'],
 'A1.4': ['position and place',
          'physical actions',
          'quantities and amounts',
          'travel and holidays',
          'phone and internet',
          'space and the universe',
          'thinking and knowledge',
          'feelings and emotions',
          'relationships and social life',
          'character and personality',
          'change and development',
          'school and education',
          'language and words',
          'science and research',
          'office and documents',
          'success and failure',
          'film, TV and theatre',
          'crime and police',
          'health and fitness'],
 'A1.5': ['health and fitness',
          'nature and landscape',
          'animals',
          'materials and substances',
          'town and buildings',
          'tools and equipment',
          'sport and games',
          'hobbies and free time',
          'music',
          'art and design',
          'books and reading',
          'media and news',
          'celebrations and events',
          'time words 2/2',
          'bigger numbers',
          'degree and intensity',
          'jobs and workplace',
          'business and companies',
          'appearance',
          'safety and danger',
          'society and social issues',
          'cause and effect',
          'grammar words'],
 'A2.1': ['food',
          'cooking and kitchen',
          'feelings and emotions 1/2',
          'family',
          'time words 1/2',
          'months and seasons',
          'numbers 0-20',
          'weather',
          'house and rooms',
          'daily routine',
          'position and place 1/2',
          'quantities and amounts 1/2',
          'quality and evaluation 1/2',
          'colours'],
 'A2.2': ['possession and giving',
          'clothes and accessories',
          'shapes and sizes',
          'cleaning and housework',
          'senses and perception',
          'certainty and probability',
          'clock and time of day',
          'furniture and household objects',
          'illness and medicine',
          'body parts',
          'ordinal numbers',
          'phone and internet',
          'health and fitness',
          'celebrations and events'],
 'A2.3': ['frequency',
          'tools and equipment',
          'grammar words',
          'communication and speaking 1/2',
          'materials and substances',
          'transport and vehicles',
          'plants and gardens',
          'physical actions',
          'relationships and social life',
          'shops and shopping',
          'language and words'],
 'A2.4': ['safety and danger',
          'degree and intensity',
          'direction and movement',
          'common actions',
          'technology and computers',
          'money and payment',
          'change and development',
          'people and life stages',
          'decisions and plans',
          'appearance',
          'greetings and polite phrases'],
 'A2.5': ['other',
          'nature and landscape',
          'travel and holidays',
          'opinions and arguments',
          'rules and permission',
          'roads and traffic',
          'space and the universe',
          'hobbies and free time',
          'drinks',
          'quality and evaluation 2/2',
          'crime and police',
          'thinking and knowledge',
          'music',
          'eating out',
          'books and reading',
          'bigger numbers'],
 'A2.6': ['success and failure',
          'town and buildings',
          'sport and games',
          'character and personality',
          'feelings and emotions 2/2',
          'government and politics',
          'war and military',
          'law and justice',
          'history and tradition',
          'animals',
          'cause and effect',
          'school and education',
          'help and support',
          'religion and belief',
          'film, TV and theatre',
          'media and news',
          'society and social issues'],
 'A2.7': ['time words 2/2',
          'communication and speaking 2/2',
          'environment and climate',
          'jobs and workplace',
          'art and design',
          'position and place 2/2',
          'quantities and amounts 2/2',
          'business and companies',
          'science and research',
          'office and documents',
          'linking words'],
 'B1.1': ['cleaning and housework',
          'cooking and kitchen',
          'clock and time of day',
          'drinks',
          'furniture and household objects',
          'plants and gardens',
          'quality and evaluation 1/3',
          'position and place 1/2',
          'feelings and emotions 1/2',
          'change and development 1/2',
          'physical actions 1/2',
          'appearance',
          'colours'],
 'B1.2': ['jobs and workplace 1/2',
          'thinking and knowledge 1/2',
          'travel and holidays',
          'communication and speaking 1/2',
          'greetings and polite phrases',
          'illness and medicine',
          'quantities and amounts 1/2',
          'weather',
          'health and fitness',
          'office and documents',
          'common actions (split)'],
 'B1.3': ['common actions (split)',
          'frequency',
          'animals',
          'degree and intensity',
          'phone and internet',
          'grammar words',
          'time words',
          'relationships and social life',
          'quality and evaluation 2/3'],
 'B1.4': ['money and payment',
          'senses and perception',
          'certainty and probability',
          'rules and permission',
          'materials and substances',
          'character and personality',
          'help and support',
          'family',
          'transport and vehicles'],
 'B1.5': ['shapes and sizes',
          'cause and effect',
          'opinions and arguments',
          'celebrations and events',
          'success and failure',
          'safety and danger',
          'body parts',
          'daily routine',
          'decisions and plans',
          'hobbies and free time',
          'clothes and accessories',
          'religion and belief'],
 'B1.6': ['law and justice',
          'tools and equipment',
          'school and education',
          'film, TV and theatre',
          'nature and landscape',
          'history and tradition',
          'direction and movement',
          'roads and traffic',
          'people and life stages',
          'environment and climate',
          'language and words',
          'numbers 0-20',
          'war and military'],
 'B1.7': ['other',
          'house and rooms',
          'technology and computers',
          'economy and finance',
          'government and politics',
          'crime and police',
          'bigger numbers',
          'media and news',
          'shops and shopping',
          'linking words',
          'possession and giving',
          'jobs and workplace 2/2',
          'sport and games (split)'],
 'B1.8': ['sport and games (split)',
          'society and social issues',
          'space and the universe',
          'business and companies',
          'food',
          'feelings and emotions 2/2 (split)',
          'thinking and knowledge 2/2',
          'science and research',
          'change and development 2/2',
          'town and buildings',
          'art and design'],
 'B1.9': ['feelings and emotions 2/2 (split)',
          'communication and speaking 2/2',
          'books and reading',
          'physical actions 2/2',
          'music',
          'position and place 2/2',
          'quantities and amounts 2/2',
          'quality and evaluation 3/3'],
 'B2.1': ['physical actions 1/2',
          'illness and medicine 1/2',
          'clothes and accessories',
          'clock and time of day',
          'phone and internet',
          'feelings and emotions 1/3',
          'communication and speaking 1/3',
          'thinking and knowledge 1/3',
          'quality and evaluation 1/4',
          'time words 1/2'],
 'B2.2': ['character and personality 1/2',
          'office and documents',
          'body parts',
          'house and rooms',
          'shapes and sizes',
          'help and support 1/2',
          'shops and shopping',
          'plants and gardens',
          'money and payment',
          'grammar words',
          'technology and computers'],
 'B2.3': ['decisions and plans 1/2',
          'quantities and amounts 1/2',
          'change and development 1/2',
          'degree and intensity 1/2',
          'health and fitness',
          'relationships and social life 1/2',
          'frequency',
          'transport and vehicles',
          'colours',
          'food'],
 'B2.4': ['quality and evaluation 2/4',
          'materials and substances',
          'senses and perception',
          'feelings and emotions 2/3',
          'position and place',
          'jobs and workplace 1/2',
          'roads and traffic'],
 'B2.5': ['opinions and arguments 1/2',
          'safety and danger',
          'success and failure',
          'celebrations and events',
          'direction and movement',
          'travel and holidays',
          'tools and equipment',
          'appearance',
          'family',
          'art and design (split)'],
 'B2.6': ['art and design (split)',
          'illness and medicine 2/2',
          'certainty and probability',
          'business and companies 1/2',
          'other',
          'sport and games',
          'physical actions 2/2',
          'music',
          'furniture and household objects',
          'space and the universe'],
 'B2.7': ['town and buildings',
          'people and life stages',
          'common actions',
          'communication and speaking 2/3',
          'environment and climate',
          'history and tradition',
          'nature and landscape',
          'rules and permission',
          'books and reading',
          'quality and evaluation 3/4 (split)'],
 'B2.8': ['quality and evaluation 3/4 (split)',
          'thinking and knowledge 2/3',
          'time words 2/2',
          'crime and police',
          'cause and effect',
          'help and support 2/2',
          'cooking and kitchen',
          'possession and giving',
          'school and education',
          'linking words',
          'weather'],
 'B2.9': ['society and social issues',
          'economy and finance',
          'change and development 2/2',
          'animals',
          'law and justice',
          'war and military',
          'cleaning and housework',
          'relationships and social life 2/2',
          'media and news',
          'hobbies and free time',
          'drinks'],
 'B2.10': ['film, TV and theatre',
           'character and personality 2/2',
           'feelings and emotions 3/3',
           'science and research',
           'degree and intensity 2/2',
           'decisions and plans 2/2',
           'quantities and amounts 2/2',
           'jobs and workplace 2/2 (split)'],
 'B2.11': ['jobs and workplace 2/2 (split)',
           'communication and speaking 3/3',
           'government and politics',
           'quality and evaluation 4/4',
           'religion and belief',
           'opinions and arguments 2/2',
           'thinking and knowledge 3/3',
           'business and companies 2/2',
           'language and words'],
 'C1.1': ['space and the universe',
          'animals',
          'thinking and knowledge 1/3',
          'cooking and kitchen',
          'government and politics 1/3',
          'clothes and accessories',
          'direction and movement 1/2',
          'phone and internet',
          'communication and speaking 1/3',
          'nature and landscape',
          'quality and evaluation 1/3',
          'history and tradition',
          'bigger numbers',
          'people and life stages',
          'daily routine',
          'shops and shopping'],
 'C1.2': ['film, TV and theatre',
          'society and social issues 1/2',
          'school and education',
          'common actions 1/2',
          'body parts',
          'grammar words',
          'quantities and amounts 1/2',
          'physical actions 1/2',
          'time words 1/2',
          'cleaning and housework',
          'rules and permission 1/2'],
 'C1.3': ['feelings and emotions 1/2',
          'jobs and workplace 1/2',
          'character and personality 1/2',
          'town and buildings',
          'greetings and polite phrases',
          'change and development 1/3',
          'technology and computers',
          'health and fitness',
          'decisions and plans 1/2',
          'safety and danger',
          'family'],
 'C1.4': ['certainty and probability',
          'office and documents',
          'illness and medicine',
          'senses and perception',
          'shapes and sizes',
          'relationships and social life',
          'quality and evaluation 2/3',
          'opinions and arguments 1/2',
          'food',
          'hobbies and free time'],
 'C1.5': ['thinking and knowledge 2/3',
          'money and payment',
          'music',
          'success and failure',
          'cause and effect',
          'materials and substances',
          'celebrations and events',
          'roads and traffic',
          'furniture and household objects',
          'colours',
          'linking words',
          'travel and holidays'],
 'C1.6': ['position and place',
          'degree and intensity',
          'help and support',
          'change and development 2/3',
          'law and justice 1/2',
          'crime and police',
          'science and research (split)'],
 'C1.7': ['science and research (split)',
          'communication and speaking 2/3',
          'art and design',
          'appearance',
          'tools and equipment',
          'transport and vehicles',
          'environment and climate',
          'media and news',
          'language and words',
          'plants and gardens',
          'other',
          'war and military (split)'],
 'C1.8': ['war and military (split)',
          'sport and games',
          'books and reading',
          'government and politics 2/3',
          'direction and movement 2/2',
          'possession and giving',
          'religion and belief',
          'business and companies',
          'rules and permission 2/2 (split)'],
 'C1.9': ['rules and permission 2/2 (split)',
          'decisions and plans 2/2',
          'economy and finance',
          'house and rooms',
          'physical actions 2/2',
          'frequency',
          'quantities and amounts 2/2',
          'jobs and workplace 2/2',
          'common actions 2/2',
          'time words 2/2',
          'quality and evaluation 3/3 (split)'],
 'C1.10': ['quality and evaluation 3/3 (split)',
           'society and social issues 2/2',
           'feelings and emotions 2/2',
           'opinions and arguments 2/2',
           'change and development 3/3',
           'communication and speaking 3/3',
           'character and personality 2/2',
           'law and justice 2/2 (split)',
           'drinks'],
 'C2.1': ['government and politics',
          'law and justice',
          'feelings and emotions',
          'character and personality',
          'communication and speaking',
          'quality and evaluation',
          'degree and intensity',
          'change and development',
          'thinking and knowledge',
          'nature and landscape',
          'health and medicine',
          'art and design',
          'media and news',
          'society and social issues',
          'economy and finance',
          'relationships and social life',
          'physical actions',
          'appearance']}

_USER_TOPIC_COLUMNS = (
    "owner, liked, subscribed, shared, share_status, "
    "share_requested_by_user_id, share_requested_at, share_responded_at"
)


def _packs(bind) -> list[tuple[str, int, int]]:
    """(level, number, topic id) of every pack: the public word decks named like ``A1.3 Vocab``."""
    rows = bind.execute(
        sa.text("SELECT id, name FROM topic WHERE visibility = 'public' AND word_type = 'words' ORDER BY id")
    ).all()
    found: dict[tuple[str, int], int] = {}
    for topic_id, name in rows:
        match = _PACK_NAME.match((name or "").strip())
        if match:
            found.setdefault((match.group(1).upper(), int(match.group(2))), int(topic_id))
    return [(level, number, topic_id) for (level, number), topic_id in found.items()]


def _rename(bind, topic_id: int, level: str, number: int) -> None:
    bind.execute(
        sa.text("UPDATE topic SET name = :name WHERE id = :id"),
        {"name": f"{level}.{number} Vocab", "id": topic_id},
    )


def _new_order(pack: str, cards: list) -> list[int]:
    """Concept ids of a pack in their new order. ``cards``: (concept_id, group, term) in the old order."""
    first_terms = _FIRST_TERMS.get(pack, ())
    groups = list(_GROUP_ORDER.get(pack, ()))
    for _, group, _ in cards:
        if group not in groups:
            groups.append(group)
    keyed = []
    seen_first: set[str] = set()
    for index, (concept_id, group, term) in enumerate(cards):
        word = (term or "").strip().lower()
        opener = len(first_terms)
        if word in first_terms and word not in seen_first:
            seen_first.add(word)
            opener = first_terms.index(word)
        keyed.append((opener, groups.index(group), index, int(concept_id)))
    return [concept_id for *_, concept_id in sorted(keyed)]


def split_packs(bind) -> None:
    # Highest number first: A1.5 becomes A1.9 before A1.3 becomes A1.5.
    for level, number, topic_id in sorted(_packs(bind), key=lambda p: (p[0], -p[1])):
        cards = bind.execute(
            sa.text(
                """
                SELECT ct.concept_id, ct.group_name, c.term
                FROM concept_topic ct JOIN concept c ON c.id = ct.concept_id
                WHERE ct.topic_id = :topic
                ORDER BY (ct.position IS NULL), ct.position, ct.concept_id
                """
            ),
            {"topic": topic_id},
        ).all()
        order = _new_order(f"{level}.{number}", cards)
        stay, move = order[:PACK_SIZE], order[PACK_SIZE:]
        _rename(bind, topic_id, level, 2 * number - 1)
        for position, concept_id in enumerate(stay, start=1):
            bind.execute(
                sa.text("UPDATE concept_topic SET position = :p WHERE topic_id = :t AND concept_id = :c"),
                {"p": position, "t": topic_id, "c": concept_id},
            )
        if not move:
            continue
        new_id = bind.execute(
            sa.text(
                """
                INSERT INTO topic (name, description, icon, visibility, word_type, created_at)
                SELECT :name, description, icon, visibility, word_type, created_at FROM topic WHERE id = :id
                RETURNING id
                """
            ),
            {"name": f"{level}.{2 * number} Vocab", "id": topic_id},
        ).scalar_one()
        for position, concept_id in enumerate(move, start=1):
            bind.execute(
                sa.text(
                    "UPDATE concept_topic SET topic_id = :new, position = :p "
                    "WHERE topic_id = :t AND concept_id = :c"
                ),
                {"new": new_id, "p": position, "t": topic_id, "c": concept_id},
            )
        bind.execute(
            sa.text(
                f"INSERT INTO user_topic (user_id, topic_id, {_USER_TOPIC_COLUMNS}) "
                f"SELECT user_id, :new, {_USER_TOPIC_COLUMNS} FROM user_topic WHERE topic_id = :t"
            ),
            {"new": new_id, "t": topic_id},
        )


def join_packs(bind) -> None:
    packs = {(level, number): topic_id for level, number, topic_id in _packs(bind)}
    # Lowest number first: A1.3 becomes A1.2 after A1.1 and A1.2 became A1.1.
    for (level, number), topic_id in sorted(packs.items()):
        if number % 2 == 0:
            continue
        second = packs.get((level, number + 1))
        if second is not None:
            last = bind.execute(
                sa.text("SELECT COALESCE(MAX(position), 0) FROM concept_topic WHERE topic_id = :t"),
                {"t": topic_id},
            ).scalar_one()
            # A card in both halves keeps its place in the first.
            bind.execute(
                sa.text(
                    "DELETE FROM concept_topic WHERE topic_id = :second AND concept_id IN "
                    "(SELECT concept_id FROM concept_topic WHERE topic_id = :t)"
                ),
                {"second": second, "t": topic_id},
            )
            bind.execute(
                sa.text(
                    "UPDATE concept_topic SET topic_id = :t, position = position + :last WHERE topic_id = :second"
                ),
                {"t": topic_id, "last": last, "second": second},
            )
            bind.execute(sa.text("DELETE FROM user_topic WHERE topic_id = :second"), {"second": second})
            bind.execute(
                sa.text("UPDATE user_notification SET topic_id = :t WHERE topic_id = :second"),
                {"t": topic_id, "second": second},
            )
            bind.execute(sa.text("DELETE FROM topic WHERE id = :second"), {"second": second})
        _rename(bind, topic_id, level, (number + 1) // 2)


def upgrade() -> None:
    split_packs(op.get_bind())


def downgrade() -> None:
    join_packs(op.get_bind())
