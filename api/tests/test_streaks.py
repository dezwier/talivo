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


def test_calendar_and_day_streak_count_every_lesson_in_any_language(client, test_user):
    """Symbols in Japanese and words in French on one day add up, in the calendar and for the
    streak alike, whatever languages the calendar's filter names; the day is the user's own."""
    user, headers = test_user
    now = datetime.utcnow()
    with Session(engine) as session:
        for code in ("jp", "fr"):
            ensure_lang(session, code)
        stored = session.get(User, user.id)
        stored.timezone = "UTC"
        session.add(stored)
        for language, kind, minutes in (("jp", "new", 6), ("fr", "learned", 5)):
            session.add(Lesson(user_id=user.id, learning_language=language, kind=kind,
                               start_time=now - timedelta(minutes=minutes), end_time=now))
        session.commit()

    body = {"filter_config": {"visible_languages": "fr"}, "metric_type": "time"}
    response = client.post("/api/v1/user-lemma-stats/exercises-daily", json=body, headers=headers)
    assert response.status_code == 200, response.text
    today = now.date().isoformat()
    minutes = {
        row["language_code"]: {day["date"]: day["count"] for day in row["daily_data"]}
        for row in response.json()["language_data"]
    }
    assert minutes == {"fr": {today: 5}, "jp": {today: 6}}

    streaks = client.get("/api/v1/users/me/streaks", headers=headers).json()
    assert (streaks["day_streak"], streaks["practiced_today"], streaks["minutes_today"]) == (1, True, 11)


def test_summary_counts_symbols_and_rules_per_language(client, test_user):
    """A language's row has its symbols and rules beside its words, in play and graduated; a
    language learned in symbols or rules only has a row too."""
    from app.models.models import TheoryCard, UserSymbolCard, UserTheoryCard
    from app.services.platform_config import get_leitner_graduation_bin

    user, headers = test_user
    with Session(engine) as session:
        for code in ("en", "jp", "es"):
            ensure_lang(session, code)
        learn_in(session, user.id, "jp", native="en")
    _complete(client, headers, user.id, [
        _symbol(key, kind, "success", 30) for key in ("hiragana.a", "hiragana.i", "hiragana.u")
        for kind in ("symbol_discovery", "symbol_draw")
    ])
    with Session(engine) as session:
        top = get_leitner_graduation_bin()
        card = session.exec(
            sa.select(UserSymbolCard).where(UserSymbolCard.user_id == user.id, UserSymbolCard.symbol_key == "hiragana.a")
        ).scalar_one()
        card.leitner_bin = top
        session.add(card)
        rules = [
            TheoryCard(native_language_code="en", learning_language_code="es", generation=1, step=i,
                       name=f"rule {i}", cefr="A1", scope="s", example="e", catalog_llm_model="test")
            for i in range(3)
        ]
        session.add_all(rules)
        session.flush()
        for rule, leitner_bin in zip(rules, (1, top, 0)):  # the third was never learned
            session.add(UserTheoryCard(user_id=user.id, theory_card_id=rule.id, leitner_bin=leitner_bin))
        session.commit()

    response = client.post("/api/v1/user-lemma-stats/summary", json={"filter_config": {}}, headers=headers)
    assert response.status_code == 200, response.text
    rows = {row["language_code"]: row for row in response.json()["language_stats"]}
    jp, es = rows["jp"], rows["es"]
    assert (jp["has_symbols"], jp["symbols_learning_count"], jp["symbols_graduated_count"]) == (True, 3, 1)
    assert (jp["rules_learning_count"], jp["has_rules"]) == (0, False)
    assert (es["has_rules"], es["rules_learning_count"], es["rules_graduated_count"]) == (True, 2, 1)
    assert (es["has_symbols"], es["symbols_learning_count"]) == (False, 0)

    public = client.post(f"/api/v1/user-lemma-stats/public/{user.id}/summary", json={"filter_config": {}})
    assert {row["language_code"]: row["symbols_learning_count"] for row in public.json()["language_stats"]}["jp"] == 3


def test_summary_shows_symbols_only_in_languages_they_were_learned_in(client, test_user):
    """Cyrillic letters learned in Ukrainian are Russian letters too, but Russian shows none
    until symbols are learned in Russian; then both show all the letters of theirs the user knows."""
    user, headers = test_user
    with Session(engine) as session:
        for code in ("en", "uk", "ru"):
            ensure_lang(session, code)
        learn_in(session, user.id, "uk", native="en")

    def learn(language, keys):
        items = []
        for key in keys:
            for kind in ("symbol_discovery", "symbol_draw"):
                items.append({**_symbol(key, kind, "success", 30), "language_code": language})
        _complete(client, headers, user.id, items)

    def symbols():
        rows = client.post("/api/v1/user-lemma-stats/summary", json={"filter_config": {}}, headers=headers).json()
        return {row["language_code"]: (row["has_symbols"], row["symbols_learning_count"])
                for row in rows["language_stats"]}

    learn("uk", ["cyrillic.a", "cyrillic.b", "cyrillic.v"])
    assert symbols() == {"uk": (True, 3)}
    # Russian, a language of the user's for its words, shows no symbols yet.
    from app.schemas.user_lemma_script import LanguageStat
    from app.services.user_lemma_stats_service.summary_subjects import add_symbols_and_rules

    with Session(engine) as session:
        russian = LanguageStat(language_code="ru", lemma_count=4, exercise_count=0, lesson_count=0)
        rows = add_symbols_and_rules(session, user_id=user.id, stats=[russian], visible_language_codes=None)
    assert {row.language_code: (row.has_symbols, row.symbols_learning_count) for row in rows} == {
        "ru": (False, 0), "uk": (True, 3)}

    with Session(engine) as session:
        learn_in(session, user.id, "ru", native="en")
    learn("ru", ["cyrillic.d", "cyrillic.zh"])
    assert symbols() == {"uk": (True, 5), "ru": (True, 5)}
