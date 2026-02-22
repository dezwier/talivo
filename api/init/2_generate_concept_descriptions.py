"""
Legacy script removed: concept definitions were generated for word lemmas (part of speech, etc.).
Concepts are now user-created phrases only. This file is a stub that exits without changes.
"""
import sys
import logging
from pathlib import Path

script_dir = Path(__file__).parent
api_dir = script_dir.parent
sys.path.insert(0, str(api_dir))

logging.basicConfig(level=logging.INFO, format='%(asctime)s - %(levelname)s - %(message)s')
logger = logging.getLogger(__name__)


def main():
    """Deprecated: concept table is phrase-based only; no batch definition generation."""
    logger.warning(
        "This script is deprecated. Concepts are user-created phrases only. Exiting without changes."
    )
    sys.exit(0)


if __name__ == "__main__":
    try:
        main()
    except Exception as e:
        logger.error("Error: %s", e, exc_info=True)
        sys.exit(1)
