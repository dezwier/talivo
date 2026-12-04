"""Move pre-Firebase password users into Firebase Auth, keeping their passwords.

Each user with a password hash and no firebase_uid becomes a Firebase user whose
uid is the user id, with the same email and password (Firebase imports the old
unsalted SHA-256 hex hashes as SHA256 with one round). Then the user stores the
uid, so the next Firebase sign-in lands on the same account. Nothing is deleted.

    python -m scripts.import_firebase_users          # dry run: list what would happen
    python -m scripts.import_firebase_users --apply  # import

Needs DATABASE_URL and FIREBASE_SERVICE_ACCOUNT_JSON (project talivo-367f8).
Afterwards a migration can drop user.password.
"""

from __future__ import annotations

import argparse

from sqlmodel import Session, select

from app.core.database import engine
from app.models.models import User
from app.services.auth_service.firebase import _get_firebase_app


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--apply", action="store_true", help="import (default: dry run)")
    args = parser.parse_args()

    from firebase_admin import auth

    with Session(engine) as session:
        users = session.exec(
            select(User).where(User.firebase_uid.is_(None), User.password.is_not(None))
        ).all()
        batch: list[tuple[User, auth.ImportUserRecord]] = []
        for user in users:
            try:
                digest = bytes.fromhex(user.password)
            except ValueError:
                digest = b""
            if len(digest) != 32:
                print(f"skip user {user.id}: password is not a SHA-256 hex hash")
                continue
            batch.append((user, auth.ImportUserRecord(
                uid=str(user.id),
                email=user.email,
                email_verified=False,
                display_name=user.full_name or None,
                password_hash=digest,
            )))

        print(f"{len(batch)} user(s) to import")
        if not args.apply:
            for user, _ in batch:
                print(f"  would import {user.username} <{user.email}> as uid {user.id}")
            print("dry run: pass --apply to import")
            return

        _get_firebase_app()
        imported = 0
        for start in range(0, len(batch), 1000):
            chunk = batch[start : start + 1000]
            result = auth.import_users(
                [record for _, record in chunk],
                hash_alg=auth.UserImportHash.sha256(rounds=1),
            )
            failed = {error.index: error.reason for error in result.errors}
            for index, (user, _) in enumerate(chunk):
                if index in failed:
                    print(f"  failed {user.email}: {failed[index]}")
                    continue
                user.firebase_uid = str(user.id)
                session.add(user)
                imported += 1
            session.commit()
        print(f"imported {imported} of {len(batch)}")


if __name__ == "__main__":
    main()
