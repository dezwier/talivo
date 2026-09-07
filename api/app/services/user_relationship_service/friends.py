"""Friend listing and the friends leaderboard page."""

from sqlmodel import Session, or_, select

from app.models.models import User
from app.models.user_user import UserUser
from app.schemas.leaderboard import LeaderboardEntry, LeaderboardResponse
from app.services.subscription_service.service import get_subscriber_user_ids
from app.services.user_service.public_dto import public_user_response

__all__ = ["list_friend_ids", "build_friends_leaderboard"]


def list_friend_ids(session: Session, current_user_id: int) -> list[int]:
    """IDs of accepted friends, taking the other side of each pair row."""
    rows = session.exec(
        select(UserUser).where(
            UserUser.relationship_type == "friend",
            or_(
                UserUser.user_id1 == current_user_id,
                UserUser.user_id2 == current_user_id,
            ),
        )
    ).all()
    return [
        row.user_id2 if row.user_id1 == current_user_id else row.user_id1
        for row in rows
    ]


def build_friends_leaderboard(
    session: Session,
    current_user_id: int,
    *,
    page: int,
    limit: int,
    offset: int,
) -> LeaderboardResponse:
    """Alphabetical friends page.

    ``offset``/``limit`` are authoritative; the reported ``page``/``page_size``
    are derived from them. Counts are always 0 — this reuses the leaderboard
    shape for a plain friend list.
    """
    friend_ids = list_friend_ids(session, current_user_id)

    friends = []
    if friend_ids:
        friends = session.exec(
            select(User).where(User.id.in_(friend_ids)).order_by(User.username.asc())
        ).all()

    total = len(friends)
    start_idx = offset
    end_idx = min(offset + limit, total)
    page_size = limit
    page = (offset // limit) + 1 if limit else page
    total_pages = (total + page_size - 1) // page_size if total > 0 else 0
    paginated_friends = friends[start_idx:end_idx]
    subscriber_ids = get_subscriber_user_ids(session, [u.id for u in paginated_friends])

    entries: list[LeaderboardEntry] = [
        LeaderboardEntry(
            user=public_user_response(user, is_subscriber=user.id in subscriber_ids),
            count=0,
            rank=idx,
        )
        for idx, user in enumerate(paginated_friends, start=start_idx + 1)
    ]

    return LeaderboardResponse(
        entries=entries,
        total=total,
        page=page,
        page_size=page_size,
        total_pages=total_pages,
    )
