"""Prefill jobs do a topic level in every language before the next level."""
from app.crons.topic_filter import topic_level_key


def test_topic_levels_sort_in_level_order_and_no_topic_last():
    names = ["A2 Vocab", None, "A1.10 Vocab", "A1.2 Vocab", "A1.1 Vocab", "", "A1 Vocab"]
    ordered = sorted(names, key=topic_level_key)
    assert ordered[:5] == ["A1 Vocab", "A1.1 Vocab", "A1.2 Vocab", "A1.10 Vocab", "A2 Vocab"]
    assert set(ordered[5:]) == {None, ""}

