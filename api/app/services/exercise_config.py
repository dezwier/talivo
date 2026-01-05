"""
Exercise configuration for different card modes.
"""
from typing import List, Dict, Any, Optional
from app.models.enums import ExerciseType


def get_exercise_config(card_mode: str) -> List[Dict[str, Any]]:
    """
    Get exercise configuration for a given card mode.
    
    Args:
        card_mode: 'new' or 'learned'
    
    Returns:
        List of exercise configuration entries
    """
    if card_mode == 'new':
        return NEW_CARDS_EXERCISE_CONFIG
    elif card_mode == 'learned':
        return LEARNED_CARDS_EXERCISE_CONFIG
    else:
        raise ValueError(f"Invalid card_mode: {card_mode}. Must be 'new' or 'learned'")


# New cards exercise configuration
# Lesson Flow:
# 1. Discovery card per concept
# 2. Discovery summary card (once, after all discoveries)
# 3. Match info image: one per concept
# 4. Random other match exercise: one per concept (randomly selects from 5 types)
# 5. Scaffold: one per concept
# 6. Close exercise with 33% of words missing: one per concept
# 7. Close exercise with 66% of words missing: one per concept
NEW_CARDS_EXERCISE_CONFIG: List[Dict[str, Any]] = [
    # 1. Discovery card: one per concept
    {
        'types': [ExerciseType.DISCOVERY.value],
        'per_concept': True,
        'parameters': None
    },
    
    # 2. Discovery summary: once after all discoveries
    {
        'types': [ExerciseType.SUMMARY.value],
        'per_concept': False,
        'parameters': None
    },
    
    # 3. Match info image: one per concept
    {
        'types': [ExerciseType.MATCH_INFO_IMAGE.value],
        'per_concept': True,
        'parameters': None
    },
    
    # 4. Random other match exercise: one per concept
    # Randomly selects from 5 types: match_audio_image, match_image_info, 
    # match_image_audio, match_description_phrase, match_phrase_description
    {
        'types': [
            ExerciseType.MATCH_AUDIO_IMAGE.value,
            ExerciseType.MATCH_IMAGE_INFO.value,
            ExerciseType.MATCH_IMAGE_AUDIO.value,
            ExerciseType.MATCH_DESCRIPTION_PHRASE.value,
            ExerciseType.MATCH_PHRASE_DESCRIPTION.value,
        ],
        'per_concept': True,
        'parameters': None
    },
    
    # 5. Scaffold: one per concept
    {
        'types': [ExerciseType.SCAFFOLD_FROM_IMAGE.value],
        'per_concept': True,
        'parameters': None
    },
    
    # 6. Close exercise with 33% of words missing: one per concept
    {
        'types': [ExerciseType.CLOSE_EXERCISE.value],
        'per_concept': True,
        'parameters': {
            'blankPercentage': 0.33
        }
    },
    
    # 7. Close exercise with 66% of words missing: one per concept
    {
        'types': [ExerciseType.CLOSE_EXERCISE.value],
        'per_concept': True,
        'parameters': {
            'blankPercentage': 0.66
        }
    },
]


# Learned cards exercise configuration
# For learned cards, only the close exercise with 66% blanks is used.
LEARNED_CARDS_EXERCISE_CONFIG: List[Dict[str, Any]] = [
    # Close exercise with 66% of words missing: one per concept
    {
        'types': [ExerciseType.CLOSE_EXERCISE.value],
        'per_concept': True,
        'parameters': {
            'blankPercentage': 0.66
        }
    },
]

