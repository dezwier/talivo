/// A user's streaks (`GET /users/me/streaks`, `GET /users/{id}/streaks`).
class Streaks {
  const Streaks({
    this.answerStreak = 0,
    this.answerStreakBest = 0,
    this.dayStreak = 0,
    this.dayStreakBest = 0,
    this.dayStreakMinutes = 10,
    this.practicedToday = false,
    this.minutesToday = 0,
  });

  /// Right answers in a row right now, across lessons and across symbols, words and rules.
  final int answerStreak;

  /// The longest such run ever.
  final int answerStreakBest;

  /// Days in a row with [dayStreakMinutes] of lessons, up to today or yesterday.
  final int dayStreak;
  final int dayStreakBest;

  /// What a day needs to count.
  final int dayStreakMinutes;

  /// Today counts already; when false a running [dayStreak] ends tonight.
  final bool practicedToday;
  final int minutesToday;

  factory Streaks.fromJson(Map<String, dynamic> json) => Streaks(
        answerStreak: (json['answer_streak'] as num?)?.toInt() ?? 0,
        answerStreakBest: (json['answer_streak_best'] as num?)?.toInt() ?? 0,
        dayStreak: (json['day_streak'] as num?)?.toInt() ?? 0,
        dayStreakBest: (json['day_streak_best'] as num?)?.toInt() ?? 0,
        dayStreakMinutes: (json['day_streak_minutes'] as num?)?.toInt() ?? 10,
        practicedToday: json['practiced_today'] == true,
        minutesToday: (json['minutes_today'] as num?)?.toInt() ?? 0,
      );
}
