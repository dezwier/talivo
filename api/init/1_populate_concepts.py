"""
Script to populate the concept table from words.txt file.
DEPRECATED: Concept table now only stores user-created phrases (user_id required).
Script-created concepts (part_of_speech, level, is_phrase) are no longer supported.
This script exits without modifying data.
"""
import sys
import logging
from pathlib import Path

# Add the api directory to Python path so we can import from app
script_dir = Path(__file__).parent
api_dir = script_dir.parent
sys.path.insert(0, str(api_dir))

logging.basicConfig(level=logging.INFO, format='%(asctime)s - %(levelname)s - %(message)s')
logger = logging.getLogger(__name__)


def main():
    """Entry point. Script deprecated - concepts are now user-created only."""
    logger.warning(
        "This script is deprecated. Concept table now requires user_id and no longer "
        "supports part_of_speech, level, is_phrase, frequency_bucket, or status. "
        "Exiting without changes."
    )
    sys.exit(0)


if __name__ == "__main__":
    main()
