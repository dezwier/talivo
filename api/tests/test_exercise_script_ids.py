"""Exercise ids must distinguish script units of the same concept."""

from app.services.exercise_service.service import generate_exercises


def _unit(concept_id: int, script_id: int, term: str) -> dict:
    return {
        "concept_id": concept_id,
        "learning_lemma": {
            "id": concept_id * 10 + script_id,
            "script_id": script_id,
            "translation": term,
        },
    }


def test_new_lesson_exercise_ids_are_unique_per_script():
    concepts = [_unit(7, 1, "tokyo"), _unit(7, 4, "東京")]
    exercises = generate_exercises(
        concepts,
        card_mode="new",
        config_exercises=[
            {"types": ["discovery"], "per_concept": True},
            {"types": ["match_info_image"], "per_concept": True},
            {"types": ["scaffold_from_image"], "per_concept": True},
        ],
    )

    ids = [exercise["id"] for exercise in exercises]
    assert len(ids) == len(set(ids))
    match_ids = [
        exercise["id"]
        for exercise in exercises
        if exercise["type"] == "match_info_image"
    ]
    assert match_ids == ["7_s1_match_info_image_1", "7_s4_match_info_image_1"]
    # Config index stays the last segment so due-card sorting can still parse it.
    assert all(exercise_id.rsplit("_", 1)[-1] == "1" for exercise_id in match_ids)


def test_practice_swipe_ids_are_unique_per_script():
    concepts = [_unit(7, 1, "tokyo"), _unit(7, 4, "東京")]
    exercises = generate_exercises(
        concepts,
        card_mode="learned",
        lesson_flow="practice_swipe",
    )
    ids = [exercise["id"] for exercise in exercises]
    assert ids == ["7_s1_swipe_exercise_0", "7_s4_swipe_exercise_0"]


def test_single_script_exercise_id_stays_unchanged():
    exercises = generate_exercises(
        [{"concept_id": 3, "learning_lemma": {"translation": "ciao"}}],
        card_mode="new",
        config_exercises=[{"types": ["match_info_image"], "per_concept": True}],
    )
    assert exercises[0]["id"] == "3_match_info_image_0"
