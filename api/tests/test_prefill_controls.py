import threading

from app.crons.prefill_controls import run_with_cancel_poll


def test_run_with_cancel_poll_waits_for_slow_work_after_cancel():
    started = threading.Event()
    blocked = threading.Event()
    cancel_flag = {"value": False}

    def slow_work() -> int:
        started.set()
        blocked.wait(timeout=5.0)
        return 42

    def should_cancel() -> bool:
        return cancel_flag["value"]

    result_holder: list[tuple[int | None, bool]] = []

    def runner() -> None:
        result_holder.append(
            run_with_cancel_poll(should_cancel, slow_work, poll_seconds=0.05)
        )

    thread = threading.Thread(target=runner)
    thread.start()
    try:
        assert started.wait(timeout=2.0)
        cancel_flag["value"] = True
        thread.join(timeout=0.2)
        assert thread.is_alive()
        blocked.set()
        thread.join(timeout=2.0)
        assert not thread.is_alive()
        assert result_holder == [(None, True)]
    finally:
        blocked.set()
        thread.join(timeout=1.0)
