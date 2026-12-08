"""Every request limit applies to a real route (a rule on a moved path silently limits nothing)."""
from app.core.rate_limit import RULES
from app.main import app


def test_every_rate_limit_rule_matches_a_route():
    paths = list(app.openapi()["paths"])
    dead = [rule.prefix for rule in RULES if not any(path.startswith(rule.prefix) for path in paths)]
    assert dead == []
