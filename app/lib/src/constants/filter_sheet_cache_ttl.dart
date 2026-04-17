/// TTLs for filter sheet resource cache (topic counts, scripts, background topics).
/// All filter-sheet caching reads durations from here only.
abstract final class FilterSheetCacheTtl {
  /// Per-topic card counts in the filter sheet topic list.
  static const Duration topicCounts = Duration(minutes: 10);

  /// Language script metadata for filter trailing (Cards + Learn).
  static const Duration languageScripts = Duration(hours: 18);

  /// How often the Learn screen may trigger a full [TopicsProvider.refresh] when opening the filter.
  static const Duration topicsFullRefresh = Duration(minutes: 3);
}
