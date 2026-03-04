"""
Ad hoc script: transfer topic and 6 cards (concepts) from user 'hirote' to user_id 1.
- Sets topic ownership to user 1 (user_topic: owner=true for user 1, owner=false for hirote).
- Sets concept.user_id = 1 for concepts in that topic that hirote created.

Run from api directory: python scripts/transfer_hirote_to_user_one.py
"""
import sys
from pathlib import Path

script_dir = Path(__file__).resolve().parent
api_dir = script_dir.parent
sys.path.insert(0, str(api_dir))

from sqlmodel import Session, select
from app.core.database import engine
from app.models.user import User
from app.models.concept import Concept
from app.models.concept_topic import ConceptTopic
from app.models.user_topic import UserTopic

SOURCE_USERNAME = "hirote"
TARGET_USER_ID = 1


def main() -> None:
    with Session(engine) as session:
        # 1. Resolve hirote user
        hirote = session.exec(select(User).where(User.username == SOURCE_USERNAME)).first()
        if not hirote:
            print(f"User with username '{SOURCE_USERNAME}' not found.")
            return
        hirote_id = hirote.id
        print(f"Found user '{SOURCE_USERNAME}' (id={hirote_id}).")

        # 2. Topics where hirote is owner
        owner_rows = session.exec(
            select(UserTopic.topic_id).where(
                UserTopic.user_id == hirote_id,
                UserTopic.owner == True,  # noqa: E712
            )
        ).all()
        if not owner_rows:
            print(f"No topics found where '{SOURCE_USERNAME}' is owner.")
            return

        # Use the first topic (or we could pick the one with 6 concepts)
        topic_id = owner_rows[0]
        print(f"Using topic_id={topic_id}.")

        # 3. Concepts in this topic that hirote created (the "6 cards")
        concept_ids_in_topic = session.exec(
            select(ConceptTopic.concept_id).where(ConceptTopic.topic_id == topic_id)
        ).all()
        concepts_to_transfer = session.exec(
            select(Concept).where(
                Concept.id.in_(concept_ids_in_topic),  # type: ignore[union-attr] # pylint: disable=no-member
                Concept.user_id == hirote_id,
            )
        ).all()

        if not concepts_to_transfer:
            print(f"No concepts in topic {topic_id} owned by '{SOURCE_USERNAME}'. Nothing to update for concepts.")
        else:
            print(f"Transferring {len(concepts_to_transfer)} concept(s) to user_id={TARGET_USER_ID}: {[c.id for c in concepts_to_transfer]}.")

        # 4. Transfer topic ownership to user 1
        # 4a. Set hirote's row to owner=false
        hirote_ut = session.exec(
            select(UserTopic).where(
                UserTopic.user_id == hirote_id,
                UserTopic.topic_id == topic_id,
            )
        ).first()
        if hirote_ut:
            hirote_ut.owner = False
            session.add(hirote_ut)
            print(f"Set owner=false for user_topic (user_id={hirote_id}, topic_id={topic_id}).")

        # 4b. Ensure user 1 has owner=true for this topic (insert or update)
        ut_one = session.exec(
            select(UserTopic).where(
                UserTopic.user_id == TARGET_USER_ID,
                UserTopic.topic_id == topic_id,
            )
        ).first()
        if ut_one:
            ut_one.owner = True
            session.add(ut_one)
            print(f"Set owner=true for user_topic (user_id={TARGET_USER_ID}, topic_id={topic_id}).")
        else:
            session.add(
                UserTopic(
                    user_id=TARGET_USER_ID,
                    topic_id=topic_id,
                    owner=True,
                    liked=False,
                    subscribed=False,
                    shared=False,
                )
            )
            print(f"Inserted user_topic (user_id={TARGET_USER_ID}, topic_id={topic_id}, owner=true).")

        # 5. Set creator/owner of concepts to user 1
        for c in concepts_to_transfer:
            c.user_id = TARGET_USER_ID
            session.add(c)

        session.commit()
        print("Done. Topic and concept ownership transferred to user_id=1.")


if __name__ == "__main__":
    main()
