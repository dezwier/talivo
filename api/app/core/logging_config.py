"""
Logging configuration.

`configure_logging()` sets up the root logger. Output format follows
`LOG_FORMAT`:

  - ``LOG_FORMAT=text`` (default) — keeps current human-readable behavior.
  - ``LOG_FORMAT=json`` — emits one JSON object per line including ``time``,
    ``level``, ``logger``, ``message``, and ``request_id`` (when available).

Pure addition — does not change client-visible behavior. Safe to call multiple
times; subsequent calls just reapply the configured handler.
"""
from __future__ import annotations

import json
import logging
import os
import sys
from datetime import datetime, timezone

from app.core.request_id_middleware import get_current_request_id


class _JsonFormatter(logging.Formatter):
    """Minimal JSON line formatter; no third-party dependency required."""

    def format(self, record: logging.LogRecord) -> str:
        payload = {
            "time": datetime.fromtimestamp(record.created, tz=timezone.utc).isoformat(),
            "level": record.levelname,
            "logger": record.name,
            "message": record.getMessage(),
        }
        request_id = get_current_request_id()
        if request_id:
            payload["request_id"] = request_id
        if record.exc_info:
            payload["exc_info"] = self.formatException(record.exc_info)
        return json.dumps(payload, default=str)


def configure_logging(level: int | None = None) -> None:
    """Install a stdout handler with the formatter selected by LOG_FORMAT."""
    log_format = (os.getenv("LOG_FORMAT") or "text").strip().lower()
    log_level = level if level is not None else logging.INFO

    formatter: logging.Formatter
    if log_format == "json":
        formatter = _JsonFormatter()
    else:
        formatter = logging.Formatter(
            fmt="%(asctime)s %(levelname)s %(name)s: %(message)s"
        )

    handler = logging.StreamHandler(sys.stdout)
    handler.setFormatter(formatter)

    root = logging.getLogger()
    root.setLevel(log_level)
    # Replace existing stream handlers so re-applying the config is idempotent.
    for existing in list(root.handlers):
        if isinstance(existing, logging.StreamHandler):
            root.removeHandler(existing)
    root.addHandler(handler)
