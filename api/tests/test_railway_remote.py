"""Tests for Railway SSH delegation helpers."""

from app.utils.railway_remote import strip_railway_cli_flags


def test_strip_railway_cli_flags():
    argv = [
        "--max-items",
        "5",
        "--on-railway",
        "--local-only",
        "--railway-service",
        "Web",
        "--dry-run",
    ]
    assert strip_railway_cli_flags(argv) == ["--max-items", "5", "--dry-run"]

    assert strip_railway_cli_flags(["--railway-service=Worker", "--dry-run"]) == [
        "--dry-run"
    ]
