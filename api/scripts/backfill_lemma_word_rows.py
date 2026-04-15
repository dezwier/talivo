"""
Backfill lemma_word rows for Basic Objects word lemmas.

Usage:
    cd api && python scripts/backfill_lemma_word_rows.py
"""
from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path
import sys

from sqlalchemy import func
from sqlmodel import Session, select

# Ensure `app` imports resolve when running as `python scripts/...`.
API_ROOT = Path(__file__).resolve().parents[1]
if str(API_ROOT) not in sys.path:
    sys.path.insert(0, str(API_ROOT))

from app.core.database import engine
from app.models.concept_topic import ConceptTopic
from app.models.enums import LemmaGender
from app.models.language_script import LanguageScript
from app.models.lemma_script import LemmaScript
from app.models.lemma_word import LemmaWord
from app.models.models import Lemma, Topic


@dataclass(frozen=True)
class LemmaWordSeed:
    pos: str
    gender: LemmaGender | None
    article: str | None
    example_sentence: str


def _key(language_code: str, text: str) -> tuple[str, str]:
    return language_code.strip().lower(), text.strip().lower()


# Hardcoded one-off values based on current Basic Objects vocabulary.
HARDCODED_WORD_DATA: dict[tuple[str, str], LemmaWordSeed] = {
    _key("el", "σούσι"): LemmaWordSeed("noun", LemmaGender.NEUTER, "το", "Το σούσι είναι νόστιμο."),
    _key("el", "βουνό"): LemmaWordSeed("noun", LemmaGender.NEUTER, "το", "Το βουνό είναι πολύ ψηλό."),
    _key("en", "sushi"): LemmaWordSeed("noun", None, "the", "I ate sushi for lunch."),
    _key("en", "cat"): LemmaWordSeed("noun", None, "the", "The cat is sleeping on the chair."),
    _key("en", "dog"): LemmaWordSeed("noun", None, "the", "The dog runs in the park."),
    _key("en", "water"): LemmaWordSeed("noun", None, "the", "The water is cold."),
    _key("en", "person"): LemmaWordSeed("noun", None, "the", "The person is waiting outside."),
    _key("en", "mountain"): LemmaWordSeed("noun", None, "the", "The mountain is very high."),
    _key("en", "river"): LemmaWordSeed("noun", None, "the", "The river flows to the sea."),
    _key("en", "flower"): LemmaWordSeed("noun", None, "the", "The flower smells sweet."),
    _key("en", "car"): LemmaWordSeed("noun", None, "the", "The car is parked outside."),
    _key("en", "sky"): LemmaWordSeed("noun", None, "the", "The sky is clear today."),
    _key("en", "house"): LemmaWordSeed("noun", None, "the", "The house is near the station."),
    _key("en", "sea"): LemmaWordSeed("noun", None, "the", "The sea is calm today."),
    _key("en", "station"): LemmaWordSeed("noun", None, "the", "The station is busy in the morning."),
    _key("en", "country"): LemmaWordSeed("noun", None, "the", "The country has many mountains."),
    _key("en", "salt"): LemmaWordSeed("noun", None, "the", "The salt is on the table."),
    _key("en", "moon"): LemmaWordSeed("noun", None, "the", "The moon is bright tonight."),
    _key("en", "bird"): LemmaWordSeed("noun", None, "the", "The bird sings in the tree."),
    _key("en", "summer"): LemmaWordSeed("noun", None, "the", "Summer is very hot here."),
    _key("en", "star"): LemmaWordSeed("noun", None, "the", "The star shines brightly."),
    _key("en", "forest"): LemmaWordSeed("noun", None, "the", "The forest is quiet at night."),
    _key("en", "snow"): LemmaWordSeed("noun", None, "the", "The snow is melting."),
    _key("en", "money"): LemmaWordSeed("noun", None, "the", "The money is on the table."),
    _key("it", "sushi"): LemmaWordSeed("noun", LemmaGender.MASCULINE, "il", "Il sushi è buono."),
    _key("it", "acqua"): LemmaWordSeed("noun", LemmaGender.FEMININE, "l'", "L'acqua è fredda."),
    _key("it", "neve"): LemmaWordSeed("noun", LemmaGender.FEMININE, "la", "La neve cade lentamente."),
    _key("it", "bosco"): LemmaWordSeed("noun", LemmaGender.MASCULINE, "il", "Il bosco è silenzioso."),
    _key("it", "stella"): LemmaWordSeed("noun", LemmaGender.FEMININE, "la", "La stella brilla nel cielo."),
    _key("it", "estate"): LemmaWordSeed("noun", LemmaGender.FEMININE, "l'", "L'estate è molto calda."),
    _key("it", "uccello"): LemmaWordSeed("noun", LemmaGender.MASCULINE, "l'", "L'uccello canta sull'albero."),
    _key("it", "la luna"): LemmaWordSeed("noun", LemmaGender.FEMININE, "la", "La luna è piena stasera."),
    _key("it", "sale"): LemmaWordSeed("noun", LemmaGender.MASCULINE, "il", "Il sale è sul tavolo."),
    _key("it", "paese"): LemmaWordSeed("noun", LemmaGender.MASCULINE, "il", "Il paese è molto grande."),
    _key("it", "stazione"): LemmaWordSeed("noun", LemmaGender.FEMININE, "la", "La stazione è affollata al mattino."),
    _key("it", "il mare"): LemmaWordSeed("noun", LemmaGender.MASCULINE, "il", "Il mare è calmo oggi."),
    _key("it", "casa"): LemmaWordSeed("noun", LemmaGender.FEMININE, "la", "La casa è vicina alla stazione."),
    _key("it", "gatto"): LemmaWordSeed("noun", LemmaGender.MASCULINE, "il", "Il gatto dorme sulla sedia."),
    _key("it", "il cielo"): LemmaWordSeed("noun", LemmaGender.MASCULINE, "il", "Il cielo è sereno oggi."),
    _key("it", "macchina"): LemmaWordSeed("noun", LemmaGender.FEMININE, "la", "La macchina è parcheggiata fuori."),
    _key("it", "fiore"): LemmaWordSeed("noun", LemmaGender.MASCULINE, "il", "Il fiore profuma bene."),
    _key("it", "fiume"): LemmaWordSeed("noun", LemmaGender.MASCULINE, "il", "Il fiume scorre verso il mare."),
    _key("it", "montagna"): LemmaWordSeed("noun", LemmaGender.FEMININE, "la", "La montagna è molto alta."),
    _key("it", "persona"): LemmaWordSeed("noun", LemmaGender.FEMININE, "la", "La persona aspetta fuori."),
    _key("it", "cane"): LemmaWordSeed("noun", LemmaGender.MASCULINE, "il", "Il cane corre nel parco."),
    _key("jp", "寿司"): LemmaWordSeed("noun", None, None, "寿司を食べます。"),
    _key("jp", "猫"): LemmaWordSeed("noun", None, None, "猫が椅子の上で寝ています。"),
    _key("jp", "犬"): LemmaWordSeed("noun", None, None, "犬は公園で走ります。"),
    _key("jp", "水"): LemmaWordSeed("noun", None, None, "水を一杯ください。"),
    _key("jp", "人"): LemmaWordSeed("noun", None, None, "人が駅で待っています。"),
    _key("jp", "山"): LemmaWordSeed("noun", None, None, "山はとても高いです。"),
    _key("jp", "川"): LemmaWordSeed("noun", None, None, "川が海へ流れます。"),
    _key("jp", "花"): LemmaWordSeed("noun", None, None, "花がきれいです。"),
    _key("jp", "車"): LemmaWordSeed("noun", None, None, "車を運転します。"),
    _key("jp", "空"): LemmaWordSeed("noun", None, None, "空が青いです。"),
    _key("jp", "家"): LemmaWordSeed("noun", None, None, "家は駅の近くです。"),
    _key("jp", "海"): LemmaWordSeed("noun", None, None, "海は静かです。"),
    _key("jp", "駅"): LemmaWordSeed("noun", None, None, "駅は朝に混みます。"),
    _key("jp", "国"): LemmaWordSeed("noun", None, None, "その国は山が多いです。"),
    _key("jp", "塩"): LemmaWordSeed("noun", None, None, "塩を少し入れてください。"),
    _key("jp", "月"): LemmaWordSeed("noun", None, None, "今夜は月が明るいです。"),
    _key("jp", "鳥"): LemmaWordSeed("noun", None, None, "鳥が木で鳴いています。"),
    _key("jp", "夏"): LemmaWordSeed("noun", None, None, "夏はとても暑いです。"),
    _key("jp", "星"): LemmaWordSeed("noun", None, None, "星が明るく光っています。"),
    _key("jp", "森"): LemmaWordSeed("noun", None, None, "森は夜に静かです。"),
    _key("jp", "雪"): LemmaWordSeed("noun", None, None, "雪が降っています。"),
    _key("jp", "銭"): LemmaWordSeed("noun", None, None, "銭を数えます。"),
    _key("nl", "geld"): LemmaWordSeed("noun", LemmaGender.NEUTER, "het", "Het geld ligt op tafel."),
    _key("th", "ภูเขา"): LemmaWordSeed("noun", None, None, "ภูเขานั้นสูงมาก"),
    _key("zh", "山"): LemmaWordSeed("noun", None, None, "这座山很高。"),
}


def main() -> None:
    inserted = 0
    updated = 0
    untouched = 0

    with Session(engine) as session:
        rows = session.exec(
            select(
                Lemma.id,
                Lemma.language_code,
                LemmaScript.text,
            )
            .join(LemmaScript, LemmaScript.lemma_id == Lemma.id)
            .join(
                LanguageScript,
                (LanguageScript.language_code == Lemma.language_code)
                & (LanguageScript.script_id == LemmaScript.script_id),
            )
            .join(ConceptTopic, ConceptTopic.concept_id == Lemma.concept_id)
            .join(Topic, Topic.id == ConceptTopic.topic_id)
            .where(func.lower(func.trim(Topic.name)) == "basic objects")
            .where(Lemma.entry_kind == "word")
            .where(LanguageScript.is_default == True)  # noqa: E712
            .order_by(Lemma.id.asc())
        ).all()

        missing_mappings: list[tuple[int, str, str]] = []
        used_keys: set[tuple[str, str]] = set()

        for lemma_id, language_code, text in rows:
            key = _key(language_code, text)
            seed = HARDCODED_WORD_DATA.get(key)
            if seed is None:
                missing_mappings.append((lemma_id, language_code, text))
                continue

            used_keys.add(key)
            existing = session.get(LemmaWord, lemma_id)
            if existing is None:
                session.add(
                    LemmaWord(
                        lemma_id=lemma_id,
                        pos=seed.pos,
                        gender=seed.gender,
                        article=seed.article,
                        example_sentence=seed.example_sentence,
                    )
                )
                inserted += 1
                continue

            if (
                existing.pos != seed.pos
                or existing.gender != seed.gender
                or existing.article != seed.article
                or existing.example_sentence != seed.example_sentence
            ):
                existing.pos = seed.pos
                existing.gender = seed.gender
                existing.article = seed.article
                existing.example_sentence = seed.example_sentence
                session.add(existing)
                updated += 1
            else:
                untouched += 1

        if missing_mappings:
            missing_preview = ", ".join(
                f"(lemma_id={lemma_id}, lang={lang}, text={text})"
                for lemma_id, lang, text in missing_mappings[:8]
            )
            raise RuntimeError(
                "Missing hardcoded lemma_word mappings for Basic Objects rows: "
                f"{missing_preview}"
            )

        extra_keys = sorted(set(HARDCODED_WORD_DATA.keys()) - used_keys)
        if extra_keys:
            extra_preview = ", ".join([f"{lang}:{text}" for lang, text in extra_keys[:8]])
            raise RuntimeError(
                "Hardcoded mappings are not present in DB target set: "
                f"{extra_preview}"
            )

        session.commit()

    print(
        "lemma_word backfill complete: "
        f"inserted={inserted}, updated={updated}, untouched={untouched}, total={len(rows)}"
    )


if __name__ == "__main__":
    main()
