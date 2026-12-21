"""Shared hooks for admin-triggered prefill runs."""

from __future__ import annotations

import concurrent.futures
import sys
import time
from collections.abc import Callable
from contextvars import copy_context
from dataclasses import dataclass
from typing import TypeVar

T = TypeVar("T")


@dataclass
class PrefillRunContext:
    should_cancel: Callable[[], bool] | None = None
    log_line: Callable[[str], None] | None = None
    # Told after each item: True made, False failed (the admin run's progress bar).
    on_item: Callable[[bool], None] | None = None

    def cancelled(self) -> bool:
        return bool(self.should_cancel and self.should_cancel())

    def item_done(self, ok: bool) -> None:
        if self.on_item is not None:
            self.on_item(ok)

    def emit(self, message: str) -> None:
        text = message if message.endswith("\n") else f"{message}\n"
        line = text.rstrip("\n")
        if self.log_line is not None:
            self.log_line(line)
        else:
            sys.stdout.write(text)
            sys.stdout.flush()

    def print(self, *args: object, sep: str = " ", end: str = "\n") -> None:
        message = sep.join(str(arg) for arg in args)
        if end:
            self.emit(message if message.endswith("\n") else message + end.rstrip("\n"))
        elif self.log_line is not None:
            self.log_line(message)


def run_with_cancel_poll(
    should_cancel: Callable[[], bool] | None,
    fn: Callable[[], T],
    *,
    poll_seconds: float = 1.0,
) -> tuple[T | None, bool]:
    """
    Run blocking work in a worker thread and poll should_cancel every poll_seconds.
    Returns (result, cancelled). When cancelled, result is None and the thread may
    still finish in the background.
    """
    if should_cancel is None:
        return fn(), False

    pool = concurrent.futures.ThreadPoolExecutor(max_workers=1)
    future = pool.submit(copy_context().run, fn)
    try:
        while True:
            if should_cancel():
                pool.shutdown(wait=False, cancel_futures=True)
                return None, True
            try:
                result = future.result(timeout=poll_seconds)
            except concurrent.futures.TimeoutError:
                continue
            pool.shutdown(wait=True)
            return result, False
    except BaseException:
        pool.shutdown(wait=False, cancel_futures=True)
        raise


def sleep_with_cancel(
    seconds: float,
    should_cancel: Callable[[], bool] | None,
    *,
    chunk_seconds: float = 0.5,
) -> bool:
    """Sleep up to seconds, returning True if cancel was requested."""
    if seconds <= 0:
        return bool(should_cancel and should_cancel())
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        if should_cancel and should_cancel():
            return True
        time.sleep(min(chunk_seconds, max(0.0, deadline - time.monotonic())))
    return bool(should_cancel and should_cancel())
