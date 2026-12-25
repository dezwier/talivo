"""
User service facade.

Submodules:
- :mod:`.time_windows` — week/month/year UTC ranges for leaderboards.
- :mod:`.destructive` — practice-data wipe, account deletion, "reset my data".
- :mod:`.admin_listing` — user listing + per-user stats aggregation.
- :mod:`.leaderboard` — running and per-language leaderboard queries.
- :mod:`.trophies` — trophy listing + idempotent awarding routine
  (with :class:`TrophyAwardOptions`).

Every public name is re-exported here so existing
``from app.services.user_service import …`` lines keep working without
changes; new code is encouraged to import from the submodule it needs.
"""
from .admin_listing import (
    count_users,
    get_users_by_ids,
    list_users_sorted_by_username,
)
from .destructive import (
    delete_all_user_data_keep_account,
    delete_user_account,
    delete_user_lemma_progress_for_language,
)
from .leaderboard import (
    get_graduated_leaderboard_data,
    get_graduated_leaderboard_data_by_language,
    get_graduated_words_in_period_leaderboard_data,
    get_graduated_words_in_period_leaderboard_data_by_language,
    get_graduated_words_leaderboard_data,
    get_learning_leaderboard_data,
    get_learning_leaderboard_data_by_language,
    get_learning_words_leaderboard_data,
    get_learning_words_leaderboard_data_by_language,
)
from .public_dto import public_user_response
from .streaks import DAY_STREAK_MINUTES, Streaks, record_lesson_answers, streaks_for
from .time_windows import get_time_frame_range
from .trophies import (
    TrophyAwardOptions,
    award_trophies_for_period,
    clear_all_trophies,
    get_period_end,
    get_trophies_for_user,
)

__all__ = [
    # admin_listing
    "count_users",
    "get_users_by_ids",
    "list_users_sorted_by_username",
    "public_user_response",
    # destructive
    "delete_all_user_data_keep_account",
    "delete_user_account",
    "delete_user_lemma_progress_for_language",
    # leaderboard
    "get_graduated_leaderboard_data",
    "get_graduated_leaderboard_data_by_language",
    "get_learning_leaderboard_data",
    "get_learning_leaderboard_data_by_language",
    "get_graduated_words_in_period_leaderboard_data",
    "get_graduated_words_in_period_leaderboard_data_by_language",
    "get_graduated_words_leaderboard_data",
    "get_learning_words_leaderboard_data",
    "get_learning_words_leaderboard_data_by_language",
    # time_windows
    "get_time_frame_range",
    # streaks
    "DAY_STREAK_MINUTES",
    "Streaks",
    "record_lesson_answers",
    "streaks_for",
    # trophies
    "TrophyAwardOptions",
    "award_trophies_for_period",
    "clear_all_trophies",
    "get_period_end",
    "get_trophies_for_user",
]
