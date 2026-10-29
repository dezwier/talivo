"""
Exercise generation service for creating exercises from concepts.
"""
import random
from typing import List, Dict, Any, Optional
from app.models.enums import ExerciseType
from app.services.exercise_service.config import get_exercise_config


def _concept_id_for_exercise(concept: Dict[str, Any]) -> Any:
    return concept.get("id") or concept.get("concept_id") or concept.get("conceptId", "unknown")


def _script_id_for_exercise(concept: Dict[str, Any]) -> Any:
    """Script of this lesson unit, when the concept payload is one lemma script."""
    learning = concept.get("learning_lemma") or concept.get("learningLemma")
    if isinstance(learning, dict):
        script_id = learning.get("script_id")
        if script_id is None:
            script_id = learning.get("scriptId")
        if script_id is not None:
            return script_id
    script_id = concept.get("script_id")
    if script_id is None:
        script_id = concept.get("scriptId")
    return script_id


def _exercise_id(concept: Dict[str, Any], exercise_type: str, config_index: int) -> str:
    """Id unique per concept, script, type, and config step.

    Lesson generation returns one unit per learning script. Two scripts of the
    same concept would otherwise share ``{concept}_{type}_{index}``. The lesson
    carousel and match/swipe widgets key state by that id, so the second script
    keeps the first script's answered state and cannot be completed.
    """
    concept_id = _concept_id_for_exercise(concept)
    script_id = _script_id_for_exercise(concept)
    if script_id is None:
        return f"{concept_id}_{exercise_type}_{config_index}"
    return f"{concept_id}_s{script_id}_{exercise_type}_{config_index}"


def _is_match_exercise(exercise_type: str) -> bool:
    """Check if an exercise type is a match exercise that needs shuffled options."""
    match_exercises = {
        ExerciseType.MATCH_INFO_IMAGE.value,
        ExerciseType.MATCH_AUDIO_IMAGE.value,
        ExerciseType.MATCH_IMAGE_INFO.value,
        ExerciseType.MATCH_IMAGE_AUDIO.value,
        ExerciseType.MATCH_DESCRIPTION_PHRASE.value,
        ExerciseType.MATCH_PHRASE_DESCRIPTION.value,
    }
    return exercise_type in match_exercises


def _generate_exercise_data(
    exercise_type: str,
    _concept: Dict[str, Any],
    all_concepts: List[Dict[str, Any]],
    shuffled_options: Optional[List[Dict[str, Any]]],
    parameters: Optional[Dict[str, Any]],
) -> Optional[Dict[str, Any]]:
    """
    Generate type-specific exercise data.
    
    Args:
        exercise_type: The exercise type
        concept: The concept data for this exercise
        all_concepts: All concepts in the lesson
        shuffled_options: Shuffled list of concepts for match exercises
        parameters: Optional parameters for the exercise
    
    Returns:
        Exercise data dict or None
    """
    if exercise_type == ExerciseType.DISCOVERY.value:
        # Discovery doesn't need additional data
        return None
    elif exercise_type == ExerciseType.SUMMARY.value:
        # Summary exercise needs all concepts to show in grid
        return {'all_concepts': all_concepts}
    elif exercise_type in {
        ExerciseType.MATCH_INFO_IMAGE.value,
        ExerciseType.MATCH_AUDIO_IMAGE.value,
        ExerciseType.MATCH_IMAGE_INFO.value,
        ExerciseType.MATCH_IMAGE_AUDIO.value,
        ExerciseType.MATCH_DESCRIPTION_PHRASE.value,
        ExerciseType.MATCH_PHRASE_DESCRIPTION.value,
    }:
        # Match exercises need all concepts to show as options
        # Each card gets its own shuffled list for random option ordering
        return {'all_concepts': shuffled_options if shuffled_options else all_concepts}
    elif exercise_type == ExerciseType.SCAFFOLD_FROM_IMAGE.value:
        # ScaffoldFromImage doesn't need additional data, uses concept's learning_lemma
        return parameters
    elif exercise_type == ExerciseType.CLOSE_EXERCISE.value:
        # CloseExercise uses concept's learning_lemma and optional parameters (blankPercentage, blankCount)
        return parameters
    elif exercise_type == ExerciseType.CLOSE_FREE_EXERCISE.value:
        # ClozeFree uses concept's learning_lemma only; no blank parameters
        return parameters
    elif exercise_type == ExerciseType.SWIPE_EXERCISE.value:
        return parameters
    else:
        return None


def _get_learned_exercise_for_bin(bin_number: Optional[int]) -> tuple:
    """
    Return (exercise_type, parameters) for a learned card based on its Leitner bin.
    - Bin 1: all cloze 80% omitted
    - Bin 2: all cloze 100% omitted
    - Bin 3: cloze (100%) 3/4, clozefree 1/4
    - Bin 4: cloze (100%) 2/4, clozefree 2/4
    - Bin 5: cloze (100%) 1/4, clozefree 3/4
    - Bin 6+: all clozefree (bin 0 or None treated as 6+)
    """
    bin_val = bin_number if bin_number is not None else 0
    if bin_val >= 6:
        return (ExerciseType.CLOSE_FREE_EXERCISE.value, None)
    if bin_val == 1:
        return (ExerciseType.CLOSE_EXERCISE.value, {'blankPercentage': 0.8})
    if bin_val == 2:
        return (ExerciseType.CLOSE_EXERCISE.value, {'blankPercentage': 1.0})
    if bin_val == 3:
        use_cloze = random.random() < 0.75
        return (
            ExerciseType.CLOSE_EXERCISE.value if use_cloze else ExerciseType.CLOSE_FREE_EXERCISE.value,
            {'blankPercentage': 1.0} if use_cloze else None,
        )
    if bin_val == 4:
        use_cloze = random.random() < 0.5
        return (
            ExerciseType.CLOSE_EXERCISE.value if use_cloze else ExerciseType.CLOSE_FREE_EXERCISE.value,
            {'blankPercentage': 1.0} if use_cloze else None,
        )
    if bin_val == 5:
        use_cloze = random.random() < 0.25
        return (
            ExerciseType.CLOSE_EXERCISE.value if use_cloze else ExerciseType.CLOSE_FREE_EXERCISE.value,
            {'blankPercentage': 1.0} if use_cloze else None,
        )
    # bin 0 or other: clozefree
    return (ExerciseType.CLOSE_FREE_EXERCISE.value, None)


def generate_exercises(
    concepts: List[Dict[str, Any]],
    card_mode: str = 'new',
    config_exercises: Optional[List[Dict[str, Any]]] = None,
    due_concept_ids: Optional[set] = None,
    lesson_flow: Optional[str] = None,
) -> List[Dict[str, Any]]:
    """
    Generate all exercises for a list of concepts.
    
    For learned (review) cards, exercise type is determined per concept by Leitner bin.
    For new cards, uses the provided exercise config.
    
    After generation, exercises are sorted so that exercises from due concepts come first,
    while maintaining the exercise type grouping within each group (due vs not due).
    
    Args:
        concepts: List of concepts, each with learning_lemma and native_lemma. For learned cards, each may have leitner_bin.
        card_mode: 'new' or 'learned' (used if config_exercises is not provided)
        config_exercises: Optional list of exercise configuration entries. Ignored for learned mode.
        due_concept_ids: Optional set of concept IDs that are due for review.
    
    Returns:
        List of exercise dictionaries with id, type, concept, and exercise_data
    """
    exercises: List[Dict[str, Any]] = []

    # Learned (review) cards: one exercise per concept, type and params decided by bin
    if card_mode == 'learned':
        use_swipe_practice = lesson_flow == 'practice_swipe'
        for concept in concepts:
            bin_number = concept.get('leitner_bin') or concept.get('leitnerBin')
            if use_swipe_practice:
                selected_type, parameters = (ExerciseType.SWIPE_EXERCISE.value, None)
            else:
                selected_type, parameters = _get_learned_exercise_for_bin(bin_number)
            exercise_id = _exercise_id(concept, selected_type, 0)
            exercise_data = _generate_exercise_data(
                selected_type,
                concept,
                concepts,
                None,
                parameters,
            )
            exercises.append({
                'id': exercise_id,
                'type': selected_type,
                'concept': concept,
                'exercise_data': exercise_data,
            })
        if due_concept_ids is not None and len(due_concept_ids) > 0:
            due_concept_ids_set = {int(cid) for cid in due_concept_ids if cid is not None}
            concept_id_to_index = {}
            for i, concept in enumerate(concepts):
                cid = concept.get('id') or concept.get('concept_id') or concept.get('conceptId')
                if cid is not None:
                    try:
                        concept_id_to_index[int(cid)] = i
                    except (ValueError, TypeError):
                        pass

            def learned_sort_key(ex: Dict[str, Any]) -> tuple:
                c = ex.get('concept', {})
                cid = c.get('id') or c.get('concept_id') or c.get('conceptId')
                is_due = False
                if cid is not None:
                    try:
                        is_due = int(cid) in due_concept_ids_set
                    except (ValueError, TypeError):
                        pass
                idx = concept_id_to_index.get(int(cid) if cid is not None else None, 999999)
                return (not is_due, idx, 0)

            exercises.sort(key=learned_sort_key)
        return exercises

    # Use provided config or default to card_mode config (new cards)
    if config_exercises is None:
        config_exercises = get_exercise_config(card_mode, lesson_flow=lesson_flow)
    
    # Generate exercises grouped by type, respecting config order
    for config_index, config_entry in enumerate(config_exercises):
        exercise_types = config_entry['types']
        per_concept = config_entry['per_concept']
        parameters = config_entry.get('parameters')
        
        if per_concept:
            # For alternatives, create a shuffled list and cycle through without replacement
            # Only reuse types when there are more concepts than available types
            shuffled_types = None
            type_index = 0
            
            if len(exercise_types) > 1:
                # Multiple types (alternatives): shuffle once and cycle through without replacement
                shuffled_types = exercise_types.copy()
                random.shuffle(shuffled_types)
            
            # Generate one exercise per concept for this config entry
            for concept in concepts:
                # Select exercise type:
                # - If single type (len == 1), always use that type for all concepts
                # - If multiple types (alternatives), cycle through shuffled list without replacement
                if len(exercise_types) == 1:
                    selected_type = exercise_types[0]  # Single type: use it for all concepts
                else:
                    # Alternatives: cycle without replacement
                    selected_type = shuffled_types[type_index % len(shuffled_types)]
                    type_index += 1
                
                # For match exercises, create a new shuffled list of options for each card
                shuffled_options = None
                if _is_match_exercise(selected_type):
                    shuffled_options = concepts.copy()
                    random.shuffle(shuffled_options)
                
                # Id includes the learning script so two scripts of one concept
                # do not reuse match/swipe widget state. Config index stays last.
                exercise_id = _exercise_id(concept, selected_type, config_index)
                
                # Generate exercise data
                exercise_data = _generate_exercise_data(
                    selected_type,
                    concept,
                    concepts,
                    shuffled_options,
                    parameters,
                )
                
                exercises.append({
                    'id': exercise_id,
                    'type': selected_type,
                    'concept': concept,
                    'exercise_data': exercise_data,
                })
        else:
            # Generate one exercise for all concepts (e.g., summary)
            # Select exercise type: if multiple types, randomly select one
            if len(exercise_types) == 1:
                selected_type = exercise_types[0]
            else:
                selected_type = random.choice(exercise_types)
            
            exercise_id = f'{selected_type}_all_concepts_{config_index}'
            
            # Summary doesn't need shuffled options
            exercise_data = _generate_exercise_data(
                selected_type,
                {},  # Empty concept for summary-type exercises
                concepts,
                None,
                parameters,
            )
            
            exercises.append({
                'id': exercise_id,
                'type': selected_type,
                'concept': {},  # Empty concept for summary-type exercises
                'exercise_data': exercise_data,
            })
    
    # Sort exercises so due exercises come first, while maintaining exercise type grouping
    if due_concept_ids is not None and len(due_concept_ids) > 0:
        # Ensure due_concept_ids is a set of integers for fast lookup
        due_concept_ids_set = {int(cid) for cid in due_concept_ids if cid is not None}
        
        # Create a mapping of concept IDs to their index in the original concepts list
        # This preserves the order of concepts (due concepts are already first in the list)
        concept_id_to_index = {}
        for idx, concept in enumerate(concepts):
            # Concept can have 'id', 'concept_id', or 'conceptId' (camelCase from frontend)
            concept_id = concept.get('id') or concept.get('concept_id') or concept.get('conceptId')
            
            # Convert to int if it's a string or ensure it's an int
            if concept_id is not None:
                try:
                    concept_id = int(concept_id)
                    concept_id_to_index[concept_id] = idx
                except (ValueError, TypeError):
                    pass  # Skip invalid concept IDs
        
        def get_sort_key(exercise: Dict[str, Any]) -> tuple:
            """Get sort key for exercise: (is_due, concept_index, config_index)"""
            concept = exercise.get('concept', {})
            # Concept can have 'id', 'concept_id', or 'conceptId' (camelCase from frontend)
            concept_id = concept.get('id') or concept.get('concept_id') or concept.get('conceptId')
            
            # Convert to int and check if due
            is_due = False
            if concept_id is not None:
                try:
                    concept_id = int(concept_id)
                    is_due = concept_id in due_concept_ids_set
                except (ValueError, TypeError):
                    concept_id = None
            
            # Get concept index to maintain order within each group
            concept_index = concept_id_to_index.get(concept_id, 999999)
            
            # Get config index from exercise ID to maintain exercise type grouping
            # Extract config_index from exercise ID (format: concept_id_type_configIndex or type_all_concepts_configIndex)
            exercise_id = exercise.get('id', '')
            config_index = 0
            if '_' in exercise_id:
                parts = exercise_id.split('_')
                try:
                    config_index = int(parts[-1])
                except (ValueError, IndexError):
                    pass
            
            # Return (not is_due, concept_index, config_index) so due exercises (is_due=True -> not is_due=False) sort first
            return (not is_due, concept_index, config_index)
        
        exercises.sort(key=get_sort_key)
    
    return exercises


def calculate_cloze_blanks(
    phrase: str,
    blank_percentage: Optional[float] = None,
    blank_count: Optional[int] = None,
) -> List[int]:
    """
    Calculate which word indices to blank in a cloze exercise.

    Args:
        phrase: The phrase to process (words separated by spaces)
        blank_percentage: Percentage of words to blank (0.0-1.0). 1.0 = all words blank.
        blank_count: Exact number of words to blank

    Returns:
        List of word indices to blank (0-based), sorted

    Note:
        - 100% (blank_percentage >= 1.0) blanks all words.
        - Single-word phrase is always blanked regardless of config.
        - Word parsing (separating punctuation) is handled by the frontend
    """
    # Split phrase by spaces and filter out empty strings
    words = [w.strip() for w in phrase.split(' ') if w.strip()]

    if len(words) == 0:
        return []

    # Single word: always blank it regardless of config
    if len(words) == 1:
        return [0]

    # Calculate number of blanks to use
    if blank_count is not None:
        num_blanks = min(blank_count, len(words))
    elif blank_percentage is not None:
        if blank_percentage >= 1.0:
            num_blanks = len(words)  # 100% missing: all words blank
        else:
            num_blanks = round(len(words) * blank_percentage)
            num_blanks = min(num_blanks, len(words) - 1)
            num_blanks = max(num_blanks, 1)
    else:
        num_blanks = min(1, len(words) - 1)

    # Select random indices to blank out
    available_indices = list(range(len(words)))
    random.shuffle(available_indices)
    blank_indices = sorted(available_indices[:num_blanks])

    return blank_indices

