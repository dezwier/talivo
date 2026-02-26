#!/usr/bin/env python3
"""
One-time migration: create Firebase users for existing app users who have no firebase_uid.

Prerequisites:
- GOOGLE_APPLICATION_CREDENTIALS set (or default credentials)
- Firebase Auth enabled (Email/Password provider)
- Database with user table and firebase_uid column (run migration 078 first)

For each User where firebase_uid is None and email is not a placeholder:
- Creates a Firebase user with that email and a random temporary password.
- Sets User.firebase_uid to the new Firebase UID.
- User must use "Forgot password" in the app to set a new password and sign in.

Run from api/ directory:
  python scripts/migrate_users_to_firebase.py [--dry-run]
"""
import argparse
import os
import secrets
import sys

# Add api to path so app imports work
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from sqlmodel import Session, select
from app.core.database import engine
from app.models.models import User, UserAuthIdentity
from app.services.firebase_auth import _get_firebase_app


def main() -> None:
    parser = argparse.ArgumentParser(description="Migrate existing users to Firebase (set firebase_uid)")
    parser.add_argument("--dry-run", action="store_true", help="Only print what would be done")
    args = parser.parse_args()
    dry_run = args.dry_run
    if dry_run:
        print("DRY RUN - no changes will be made")

    try:
        _get_firebase_app()
    except Exception as e:
        print(f"Firebase not configured: {e}")
        print("Set GOOGLE_APPLICATION_CREDENTIALS (path to JSON) or FIREBASE_SERVICE_ACCOUNT_JSON (raw JSON).")
        sys.exit(1)

    from firebase_admin import auth as firebase_auth

    with Session(engine) as session:
        users = session.exec(
            select(User).where(User.firebase_uid.is_(None))
        ).all()
        to_migrate = [
            u for u in users
            if u.email and "@" in u.email and "placeholder" not in u.email.lower()
        ]
        print(f"Found {len(to_migrate)} users without firebase_uid (eligible for migration)")
        for user in to_migrate:
            try:
                temp_password = secrets.token_urlsafe(16)
                if dry_run:
                    print(f"  Would create Firebase user: {user.email} (user_id={user.id})")
                    continue
                firebase_user = firebase_auth.create_user(
                    email=user.email,
                    password=temp_password,
                    email_verified=False,
                )
                user.firebase_uid = firebase_user.uid
                session.add(user)
                existing = session.exec(
                    select(UserAuthIdentity).where(
                        UserAuthIdentity.user_id == user.id,
                        UserAuthIdentity.provider == "firebase",
                    )
                ).first()
                if not existing:
                    session.add(UserAuthIdentity(
                        user_id=user.id,
                        provider="firebase",
                        provider_user_id=firebase_user.uid,
                        email=user.email,
                    ))
                session.commit()
                print(f"  Migrated: {user.email} -> firebase_uid={firebase_user.uid}")
            except firebase_auth.EmailAlreadyExistsError:
                existing_fb = firebase_auth.get_user_by_email(user.email)
                user.firebase_uid = existing_fb.uid
                session.add(user)
                existing = session.exec(
                    select(UserAuthIdentity).where(
                        UserAuthIdentity.user_id == user.id,
                        UserAuthIdentity.provider == "firebase",
                    )
                ).first()
                if not existing:
                    session.add(UserAuthIdentity(
                        user_id=user.id,
                        provider="firebase",
                        provider_user_id=existing_fb.uid,
                        email=user.email,
                    ))
                session.commit()
                print(f"  Linked existing Firebase user: {user.email} -> firebase_uid={existing_fb.uid}")
            except Exception as e:
                session.rollback()
                print(f"  ERROR for {user.email}: {e}")
    print("Done.")


if __name__ == "__main__":
    main()
