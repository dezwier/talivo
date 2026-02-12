"""
One-off script: set concept.user_id = 7 for all concepts that belong to topics
whose created_by_user_id is 7. Run from api directory: python scripts/sync_concept_user_id_to_topic_owner.py
"""
import sys
from pathlib import Path

script_dir = Path(__file__).resolve().parent
api_dir = script_dir.parent
sys.path.insert(0, str(api_dir))

from sqlmodel import Session, select
from app.core.database import engine
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.topic import Topic

TARGET_USER_ID = 7


def main() -> None:
    with Session(engine) as session:
        # All topics owned by user 7
        topics = session.exec(
            select(Topic).where(Topic.created_by_user_id == TARGET_USER_ID)
        ).all()
        topic_ids = [t.id for t in topics]
        if not topic_ids:
            print(f"No topics found with created_by_user_id = {TARGET_USER_ID}. Nothing to do.")
            return

        # All concept_ids linked to those topics
        concept_links = session.exec(
            select(ConceptTopic.concept_id).where(
                ConceptTopic.topic_id.in_(topic_ids)  # type: ignore[attr-defined]
            )
        ).all()
        concept_ids = list(set(concept_links))
        if not concept_ids:
            print(f"Topics with created_by_user_id = {TARGET_USER_ID} have no concepts. Nothing to do.")
            return

        # Concepts that need updating (currently not user_id = 7)
        to_update = session.exec(
            select(Concept).where(
                Concept.id.in_(concept_ids),  # type: ignore[attr-defined]
                Concept.user_id != TARGET_USER_ID,
            )
        ).all()

        if not to_update:
            print(f"All {len(concept_ids)} concept(s) in those topics already have user_id = {TARGET_USER_ID}. Nothing to do.")
            return

        for c in to_update:
            c.user_id = TARGET_USER_ID
            session.add(c)

        session.commit()
        print(f"Updated user_id to {TARGET_USER_ID} for {len(to_update)} concept(s): ids {[c.id for c in to_update]}.")


if __name__ == "__main__":
    main()
