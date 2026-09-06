"""CEFR level labels shared by overall-progress milestones."""

from typing import Dict, Tuple

CEFR_LEVELS: Tuple[str, ...] = ("A1", "A2", "B1", "B2", "C1", "C2")

TRACK_VOCABULARY = "vocabulary"
TRACK_THEORY = "theory"
TRACK_COMMUNICATION = "communication"

# Band → next overall CEFR. C2 is the cap.
NEXT_CEFR: Dict[str, str] = {
    "A1": "A2",
    "A2": "B1",
    "B1": "B2",
    "B2": "C1",
    "C1": "C2",
}
