"""Streaks: right answers in a row across lessons, and days in a row with ten minutes."""
from datetime import date, datetime, timedelta, timezone

import sqlalchemy as sa
from factories import ensure_lang, learn_in, make_user
from sqlmodel import Session

from app.core.database import engine
from app.models.models import Exercise, Lesson, User
from app.services.user_service.streaks import apply_answers, day_streaks, streaks_for


def _symbol(key, kind, result, seconds_ago):
    end = datetime.utcnow() - timedelta(seconds=seconds_ago)
    return {
        "language_code": "jp", "symbol_key": key, "exercise_type": kind, "result": result,
        "start_time": (end - timedelta(seconds=5)).isoformat() + "Z", "end_time": end.isoformat() + "Z",
    }


def _complete(client, headers, user_id, symbols, cid=None):
    body = {"user_id": user_id, "kind": "new", "exercises": [], "symbol_exercises": symbols}
    if cid:
        body["client_lesson_id"] = cid
    response = client.post("/api/v1/lessons/complete", json=body, headers=headers)
    assert response.status_code == 200, response.text


def test_answer_streak_goes_on_across_lessons_and_ends_on_a_miss(client, test_user):
    user, headers = test_user
    with Session(engine) as session:
        ensure_lang(session, "jp")
        learn_in(session, user.id, "jp", native="en")

    def streaks():
        return client.get("/api/v1/users/me/streaks", headers=headers).json()

    assert (streaks()["answer_streak"], streaks()["answer_streak_best"]) == (0, 0)

    # A card that is only read (a discovery) is no answer: three right ones make three.
    _complete(client, headers, user.id, [
        _symbol("hiragana.a", "symbol_discovery", "success", 90),
        _symbol("hiragana.a", "symbol_match", "success", 80),
        _symbol("hiragana.a", "symbol_trace", "success", 70),
        _symbol("hiragana.a", "symbol_draw", "success", 60),
    ], cid="one")
    assert streaks()["answer_streak"] == 3

    # The next lesson goes on from three; a hint ends the run, and one right answer starts anew.
    lesson = [
        _symbol("hiragana.i", "symbol_match", "success", 50),
        _symbol("hiragana.i", "symbol_trace", "success", 40),
        _symbol("hiragana.i", "symbol_draw", "hint", 30),
        _symbol("hiragana.i", "symbol_match", "success", 20),
    ]
    _complete(client, headers, user.id, lesson, cid="two")
    assert (streaks()["answer_streak"], streaks()["answer_streak_best"]) == (1, 5)

    # A lesson sent twice counts once.
    _complete(client, headers, user.id, lesson, cid="two")
    assert (streaks()["answer_streak"], streaks()["answer_streak_best"]) == (1, 5)

    public = client.get(f"/api/v1/users/{user.id}/streaks").json()
    assert public["answer_streak_best"] == 5 and public["day_streak_minutes"] == 10
    assert client.get("/api/v1/users/999999/streaks").status_code == 404


def test_apply_answers_keeps_the_longest_run():
    user = User(username="u", email="u@example.com", lang_native="en", answer_streak=2, answer_streak_best=4)
    apply_answers(user, ["success", "success", "success", "fail", "success"])
    assert (user.answer_streak, user.answer_streak_best) == (1, 5)


def test_day_streaks_count_days_in_a_row_with_ten_minutes():
    today = date(2026, 3, 10)
    days = {today - timedelta(days=n): 12.0 for n in (1, 2, 3, 6, 7, 8, 9, 10)}
    days[today - timedelta(days=4)] = 9.9  # not enough: the run of five before it stands alone
    # Today is not practiced yet: the run that ended yesterday still stands.
    assert day_streaks(days, today) == (3, 5)
    assert day_streaks({**days, today: 10.0}, today) == (4, 5)
    # A day missed: nothing current, the longest stays.
    assert day_streaks(days, today + timedelta(days=1)) == (0, 5)
    assert day_streaks({}, today) == (0, 0)


def test_day_streak_uses_the_users_own_day():
    now = datetime(2026, 3, 10, 0, 30, tzinfo=timezone.utc)  # 13:30 on the 10th in Auckland
    with Session(engine) as session:
        ensure_lang(session, "en")
        user = make_user(session, prefix="streak", timezone="Pacific/Auckland")  # UTC+13 in March

        def lesson(end: datetime, minutes: int) -> None:
            session.add(Lesson(user_id=user.id, learning_language="en", kind="new",
                               start_time=end - timedelta(minutes=minutes), end_time=end))

        # 11:30 UTC on the 8th is the 9th in Auckland; two lessons of one day add up.
        lesson(datetime(2026, 3, 8, 11, 30), 6)
        lesson(datetime(2026, 3, 8, 12, 30), 5)
        # 23:00 UTC on the 9th is the 10th (today) in Auckland.
        lesson(datetime(2026, 3, 9, 23, 0), 15)
        session.commit()
        streaks = streaks_for(session, session.get(User, user.id), now=now)

    assert (streaks.day_streak, streaks.day_streak_best) == (2, 2)
    assert streaks.practiced_today and streaks.minutes_today == 15


def test_migration_fills_streaks_from_recorded_exercises():
    import importlib.util
    from pathlib import Path

    path = Path(__file__).resolve().parent.parent / "alembic/versions/234_answer_streak.py"
    spec = importlib.util.spec_from_file_location("answer_streak_migration", path)
    migration = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(migration)

    start = datetime(2026, 1, 1, 10, 0)
    with Session(engine) as session:
        ensure_lang(session, "en")
        user = make_user(session, prefix="streakfill")
        other = make_user(session, prefix="streakfill")
        user_id, other_id = user.id, other.id
        results = {
            user_id: ["success", "success", "success", "success", "fail", "success", "success"],
            other_id: ["success", "hint"],
        }
        for uid, answers in results.items():
            lesson = Lesson(user_id=uid, learning_language="en", kind="new", start_time=start, end_time=start)
            session.add(lesson)
            session.flush()
            # A discovery in the middle of a run neither adds to it nor ends it.
            session.add(Exercise(lesson_id=lesson.id, exercise_type="theory_discovery", result="success",
                                 start_time=start, end_time=start + timedelta(seconds=2)))
            for i, result in enumerate(answers):
                at = start + timedelta(seconds=i)
                session.add(Exercise(lesson_id=lesson.id, exercise_type="flashcard", result=result,
                                     start_time=at, end_time=at))
        session.commit()
        with engine.begin() as bind:
            assert migration.backfill(bind) == 2
            rows = dict((r[0], (r[1], r[2])) for r in bind.execute(sa.text(
                'SELECT id, answer_streak, answer_streak_best FROM "user" WHERE id IN (:a, :b)'
            ), {"a": user_id, "b": other_id}).fetchall())

    assert rows == {user_id: (2, 4), other_id: (0, 1)}
