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
    get_all_users,
    get_all_users_sorted_by_username,
    get_user_stats_data,
    get_users_by_ids,
    process_user_stats,
)
from .destructive import (
    delete_all_user_data_keep_account,
    delete_user_account,
    delete_user_data,
)
from .leaderboard import (
    _get_cards_learned_leaderboard_data_by_language,
    _get_cards_made_leaderboard_data_by_language,
    _get_graduated_in_period_leaderboard_data_by_language,
    get_cards_learned_leaderboard_data,
    get_cards_learned_leaderboard_data_by_language,
    get_cards_made_leaderboard_data,
    get_cards_made_leaderboard_data_by_language,
    get_graduated_in_period_leaderboard_data,
    get_graduated_in_period_leaderboard_data_by_language,
    get_graduated_leaderboard_data,
)
from .time_windows import get_time_frame_range, get_time_frame_start
from .trophies import (
    TrophyAwardOptions,
    award_trophies_for_period,
    clear_all_trophies,
    get_period_end,
    get_trophies_for_user,
)

__all__ = [
    # admin_listing
    "get_all_users",
    "get_all_users_sorted_by_username",
    "get_user_stats_data",
    "get_users_by_ids",
    "process_user_stats",
    # destructive
    "delete_all_user_data_keep_account",
    "delete_user_account",
    "delete_user_data",
    # leaderboard
    "get_cards_learned_leaderboard_data",
    "get_cards_learned_leaderboard_data_by_language",
    "get_cards_made_leaderboard_data",
    "get_cards_made_leaderboard_data_by_language",
    "get_graduated_in_period_leaderboard_data",
    "get_graduated_in_period_leaderboard_data_by_language",
    "get_graduated_leaderboard_data",
    # time_windows
    "get_time_frame_range",
    "get_time_frame_start",
    # trophies
    "TrophyAwardOptions",
    "award_trophies_for_period",
    "clear_all_trophies",
    "get_period_end",
    "get_trophies_for_user",
    # transition aliases (remove after grace period)
    "_get_cards_learned_leaderboard_data_by_language",
    "_get_cards_made_leaderboard_data_by_language",
    "_get_graduated_in_period_leaderboard_data_by_language",
]
