"""A language without a TTS voice gets no audio exercises: its cards have no clip to play."""
from app.models.enums import ExerciseType
from app.services.exercise_service.service import generate_exercises
from app.services.platform_config.exercise_defaults import NEW_CARDS_EXERCISE_CONFIG

AUDIO = {ExerciseType.MATCH_AUDIO_IMAGE.value, ExerciseType.MATCH_IMAGE_AUDIO.value}


def _concepts(language):
    return [{"id": cid, "learning_lemma": {"language_code": language}} for cid in range(1, 7)]


def test_a_language_without_a_voice_gets_no_audio_exercise():
    audio_config = [{"types": [t], "per_concept": True, "parameters": None} for t in sorted(AUDIO)]
    made = generate_exercises(_concepts("ka"), card_mode="new", config_exercises=audio_config)
    assert {e["type"] for e in made} == {
        ExerciseType.MATCH_INFO_IMAGE.value,
        ExerciseType.MATCH_IMAGE_INFO.value,
    }
    assert all(e["exercise_data"]["all_concepts"] for e in made)

    lesson = generate_exercises(_concepts("KA"), card_mode="new", config_exercises=NEW_CARDS_EXERCISE_CONFIG)
    assert not AUDIO & {e["type"] for e in lesson}
    assert len({e["id"] for e in lesson}) == len(lesson)


def test_a_language_with_a_voice_keeps_its_audio_exercises():
    audio_config = [{"types": [t], "per_concept": True, "parameters": None} for t in sorted(AUDIO)]
    made = generate_exercises(_concepts("fr"), card_mode="new", config_exercises=audio_config)
    assert {e["type"] for e in made} == AUDIO
