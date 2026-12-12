/// Leaderboard period.
enum TimeFrame {
  week,
  month,
  year;

  /// The API's `time_frame` value.
  String get apiValue => name;
}
