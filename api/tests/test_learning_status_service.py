from app.services.learning_status_service import parse_selected_learning_statuses


def test_parse_selected_learning_statuses_returns_none_for_empty_or_all():
    assert parse_selected_learning_statuses(None) is None
    assert parse_selected_learning_statuses("") is None
    assert parse_selected_learning_statuses("new,due,practiced,graduated") is None


def test_parse_selected_learning_statuses_filters_invalid_values():
    assert parse_selected_learning_statuses("new,invalid,due") == {"new", "due"}
    assert parse_selected_learning_statuses("invalid-only") is None


def test_parse_selected_learning_statuses_normalizes_case_and_spacing():
    assert parse_selected_learning_statuses("  New , DUE ") == {"new", "due"}
