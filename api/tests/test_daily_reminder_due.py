"""When the daily reminder is due: its local time passed less than two hours ago and none went out since."""
from datetime import datetime, timedelta, timezone

import pytest

from app.crons.jobs.notifications import _reminder_due

TZ = timezone(timedelta(hours=-7))  # a US Pacific evening is the early UTC morning
EIGHT_PM = 20 * 60


def at(hour: int, minute: int = 0, day: int = 12) -> datetime:
    return datetime(2026, 12, day, hour, minute, tzinfo=TZ)


@pytest.mark.parametrize(
    "now, target, last_sent, due",
    [
        (at(20, 5), EIGHT_PM, None, True),  # on time
        (at(19, 55), EIGHT_PM, None, False),  # not yet
        (at(21, 30), EIGHT_PM, None, True),  # ticks missed (downtime): caught up
        (at(22, 1), EIGHT_PM, None, False),  # too late to still remind
        (at(20, 20), EIGHT_PM, at(20, 5), False),  # already sent for this slot
        (at(20, 5), EIGHT_PM, at(20, 5, day=11), True),  # yesterday's does not count
        (at(0, 5, day=13), 23 * 60 + 50, None, True),  # 23:50 slot, ticked after midnight
        (at(0, 5, day=13), 23 * 60 + 50, at(23, 52), False),
        (at(21, 5), 21 * 60, at(20, 5), True),  # slot moved later today: its own reminder
    ],
)
def test_reminder_due(now, target, last_sent, due):
    naive_utc = last_sent.astimezone(timezone.utc).replace(tzinfo=None) if last_sent else None
    assert _reminder_due(now, target, naive_utc) is due
