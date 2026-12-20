"""Lithuanian A1 and A2 theory cards: repetition judged per card ("once" or "drill").

Cards made before the catalog prompt judged repetition (220) have none. These are the 200 A1/A2
cards of the Lithuanian course as production has them (en-lt, generation 2), judged one by one:
"drill" for the core patterns used in nearly every sentence (the case endings of the main noun
classes -as, -a, -ė and adjective agreement; the model verbs būti, turėti, norėti, galėti,
dirbti, kalbėti, valgyti, eiti and the reflexive mokytis, with dirbti's past and future; prepositions
with their case; negation with the genitive and double negation; patinka, reikia, eiti/važiuoti,
the partitive genitive; comparatives); "once" for sounds and letters, facts about the language,
words and fixed phrases, question words, conjunctions, numbers, pronoun forms, verbs that follow a
drilled pattern and less frequent forms (superlatives, prepositions of place beyond į/iš/ant).

Found by name among the Lithuanian A1/A2 cards of every native language and generation; only a
card without a repetition is set. A name not here stays NULL.

The downgrade clears what this set.

Revision ID: 222_lt_repetition
Revises: 221_language_variant_groups
"""

import sqlalchemy as sa

from alembic import op

revision = "222_lt_repetition"
down_revision = "221_language_variant_groups"
branch_labels = None
depends_on = None

DRILL = (
    # A1
    "morphology.but_i.first_singular",
    "morphology.but_i.second_singular",
    "morphology.but_i.third_person",
    "morphology.tureti.first_singular",
    "morphology.tureti.second_singular",
    "morphology.tureti.third_person",
    "syntax.objects.accusative",
    "morphology.accusative.masculine_as",
    "morphology.accusative.feminine_a",
    "syntax.adjectives.predicate_agreement",
    "morphology.locative.masculine_as",
    "morphology.locative.feminine_a",
    "syntax.location.locative",
    "morphology.dirbti.present_singular",
    "morphology.genitive.feminine_a",
    "syntax.prepositions.is",
    "morphology.noreti.present_singular",
    "morphology.but_i.present_plural",
    "morphology.dirbti.present_plural",
    "morphology.nouns.masculine_as_plural",
    "morphology.nouns.feminine_a_plural",
    "morphology.adjectives.masculine_as_plural",
    "morphology.adjectives.feminine_a_plural",
    "morphology.accusative.feminine_e_dot",
    "morphology.nouns.feminine_e_dot_plural",
    "morphology.locative.feminine_e_dot",
    "morphology.valgyti.present_singular",
    "morphology.galeti.present_singular",
    "morphology.dirbti.past_singular",
    "morphology.dirbti.past_plural",
    "morphology.but_i.past_singular",
    "morphology.dirbti.future_singular",
    "morphology.dirbti.future_plural",
    "morphology.genitive.masculine_as",
    "syntax.negation.object_genitive",
    # A2
    "morphology.tureti.present_plural",
    "morphology.noreti.present_plural",
    "morphology.galeti.present_plural",
    "morphology.valgyti.present_plural",
    "morphology.accusative.masculine_as_plural",
    "morphology.accusative.feminine_a_plural",
    "morphology.accusative.feminine_e_dot_plural",
    "syntax.prepositions.i_direction",
    "morphology.instrumental.masculine_as_singular",
    "morphology.instrumental.feminine_a_singular",
    "morphology.instrumental.feminine_e_dot_singular",
    "morphology.kalbeti.present_singular",
    "morphology.kalbeti.present_plural",
    "morphology.mokytis.present_singular",
    "morphology.mokytis.present_plural",
    "morphology.dative.masculine_as_singular",
    "morphology.dative.feminine_a_singular",
    "morphology.dative.feminine_e_dot_singular",
    "morphology.genitive.masculine_as_plural",
    "morphology.genitive.feminine_a_plural",
    "morphology.genitive.feminine_e_dot_plural",
    "morphology.but_i.past_plural",
    "morphology.but_i.future_singular",
    "morphology.but_i.future_plural",
    "morphology.eiti.present_singular",
    "morphology.eiti.present_plural",
    "morphology.eiti.past_singular",
    "morphology.eiti.past_plural",
    "lexicon_semantics.movement.eiti_vs_vaziuoti",
    "morphology.locative.masculine_as_plural",
    "morphology.locative.feminine_a_plural",
    "morphology.locative.feminine_e_dot_plural",
    "syntax.prepositions.ant",
    "syntax.infinitive.reikia",
    "syntax.liking.patinka",
    "morphology.comparative.masculine_singular",
    "morphology.comparative.feminine_singular",
    "syntax.negation.nieko",
    "syntax.negation.niekas",
    "syntax.genitive.partitive",
)

ONCE = (
    # A1
    "introduction.language.family",
    "introduction.script.alphabet",
    "introduction.nouns.gender",
    "introduction.articles.absent",
    "phonology.consonants.caron_c",
    "phonology.consonants.caron_s",
    "phonology.consonants.caron_z",
    "phonology.consonants.c",
    "phonology.consonants.j",
    "phonology.vowels.e_dot",
    "phonology.vowels.y",
    "phonology.vowels.u_macron",
    "phonology.vowels.a_ogonek",
    "phonology.vowels.ie",
    "phonology.vowels.uo",
    "orthography.stress.unmarked",
    "pragmatics.greetings.labas",
    "pragmatics.greetings.laba_diena",
    "pragmatics.farewells.viso_gero",
    "discourse.answers.taip",
    "discourse.answers.ne",
    "syntax.subjects.omission",
    "morphology.pronouns.first_second_singular",
    "morphology.pronouns.third_singular",
    "syntax.word_order.basic",
    "morphology.nouns.masculine_as",
    "morphology.nouns.feminine_a",
    "syntax.predicates.noun_nominative",
    "morphology.negation.verb_prefix",
    "syntax.questions.intonation",
    "syntax.questions.ar",
    "syntax.questions.kas_person",
    "syntax.questions.kas_thing",
    "syntax.questions.kur",
    "orthography.capitals.names",
    "pragmatics.introductions.vardas",
    "morphology.possessives.mano_tavo",
    "morphology.demonstratives.sis_si",
    "syntax.identification.tai_yra",
    "morphology.adjectives.masculine_as",
    "morphology.adjectives.feminine_a",
    "syntax.adjectives.before_noun",
    "syntax.conjunctions.ir",
    "syntax.conjunctions.bet",
    "syntax.conjunctions.o",
    "morphology.locative.vilnius",
    "syntax.questions.is_kur",
    "syntax.infinitive.after_noreti",
    "pragmatics.requests.prasau",
    "pragmatics.thanks.aciu",
    "pragmatics.apologies.atsiprasau",
    "lexicon_semantics.numbers.one_to_three",
    "lexicon_semantics.numbers.four_to_six",
    "lexicon_semantics.numbers.seven_to_ten",
    "morphology.pronouns.first_second_plural",
    "morphology.pronouns.third_plural",
    "pragmatics.address.polite_jus",
    "morphology.nouns.feminine_e_dot",
    "morphology.gerti.present_singular",
    "syntax.questions.kada",
    "lexicon_semantics.time.relative_days",
    "lexicon_semantics.time.parts_of_day",
    "syntax.conjunctions.nes",
    "syntax.questions.kaip",
    "pragmatics.thanks.prasom",
    # A2
    "morphology.gerti.present_plural",
    "syntax.prepositions.prie",
    "morphology.skaityti.present_singular",
    "morphology.skaityti.present_plural",
    "morphology.gyventi.present_singular",
    "morphology.gyventi.present_plural",
    "lexicon_semantics.languages.language_adverbs",
    "morphology.moketi.present_singular",
    "morphology.negation.reflexive_prefix",
    "syntax.questions.ka_object",
    "syntax.questions.ko_genitive",
    "syntax.questions.kieno",
    "morphology.duoti.present_singular",
    "morphology.duoti.present_plural",
    "syntax.questions.kam_dative",
    "lexicon_semantics.numbers.du_masculine",
    "lexicon_semantics.numbers.dvi_feminine",
    "lexicon_semantics.numbers.three_to_nine_nouns",
    "lexicon_semantics.numbers.eleven_to_nineteen",
    "lexicon_semantics.numbers.tens",
    "morphology.gerti.past_singular",
    "morphology.gerti.past_plural",
    "morphology.gyventi.past_singular",
    "morphology.gyventi.past_plural",
    "morphology.eiti.future_singular",
    "morphology.eiti.future_plural",
    "morphology.vaziuoti.present_singular",
    "morphology.vaziuoti.present_plural",
    "syntax.transport.instrumental",
    "morphology.grizti.present_singular",
    "lexicon_semantics.home.namo",
    "lexicon_semantics.home.namie",
    "syntax.prepositions.po_location",
    "syntax.prepositions.pries_location",
    "syntax.prepositions.uz_location",
    "syntax.prepositions.tarp",
    "syntax.conjunctions.kad",
    "syntax.conjunctions.todel",
    "syntax.conjunctions.jei",
    "syntax.conjunctions.kai",
    "syntax.infinitive.after_galeti",
    "syntax.infinitive.nereikia",
    "syntax.infinitive.galima",
    "syntax.infinitive.negalima",
    "morphology.pronouns.man",
    "syntax.liking.patinka_plural",
    "syntax.adverbs.labai",
    "syntax.comparison.uz",
    "morphology.superlative.masculine_singular",
    "morphology.superlative.feminine_singular",
    "morphology.comparative.geresnis",
    "syntax.negation.niekur",
    "lexicon_semantics.indefinites.kazkas",
    "lexicon_semantics.indefinites.kazkur",
    "lexicon_semantics.time.dar_still",
    "lexicon_semantics.time.jau_already",
    "lexicon_semantics.quantity.dar_more",
    "syntax.conjunctions.arba",
    "pragmatics.requests.noreciau",
    "pragmatics.requests.gal_galetumete",
)

_WHERE = "learning_language_code = 'lt' AND cefr IN ('A1', 'A2') AND name IN :names"


def fill(bind) -> int:
    """Set the cards' repetition where it has none; returns how many cards were set."""
    count = 0
    for value, names in (("drill", DRILL), ("once", ONCE)):
        result = bind.execute(
            sa.text(f"UPDATE theory_card SET repetition = :value WHERE repetition IS NULL AND {_WHERE}")
            .bindparams(sa.bindparam("names", expanding=True)),
            {"value": value, "names": list(names)},
        )
        count += result.rowcount or 0
    return count


def upgrade() -> None:
    print(f"222_lt_repetition: {fill(op.get_bind())} Lithuanian A1/A2 cards judged")


def downgrade() -> None:
    op.get_bind().execute(
        sa.text(f"UPDATE theory_card SET repetition = NULL WHERE {_WHERE}")
        .bindparams(sa.bindparam("names", expanding=True)),
        {"names": list(DRILL + ONCE)},
    )
