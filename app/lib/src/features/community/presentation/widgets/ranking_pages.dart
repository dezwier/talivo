import 'package:flutter/widgets.dart';

import 'package:archipelago/src/features/community/domain/leaderboard_entry.dart';

/// One page of a ranking: `{success, entries, total, message}` as `UserService` gives it.
typedef RankingFetch = Future<Map<String, dynamic>> Function({
  required int offset,
  required int limit,
});

/// A ranking list shown a page at a time: its first page on every reload (another period or
/// language), then more as the learner scrolls. A reload drops the answers of older ones, first
/// page or next, so a late response never shows the wrong period or joins another list.
class RankingPages {
  RankingPages(this.label);

  /// What the list holds, for an error message ("learning words").
  final String label;

  List<LeaderboardEntry> entries = [];
  int total = 0;
  bool isLoading = true;
  bool isLoadingMore = false;
  String? error;
  int _generation = 0;

  /// The first page again. [update] is the owner's `setState`, [alive] its `mounted`.
  Future<void> reload(
    RankingFetch fetch, {
    required int limit,
    required bool showLoading,
    required void Function(VoidCallback) update,
    required bool Function() alive,
    required String Function() failedMessage,
  }) async {
    final generation = ++_generation;
    update(() {
      if (showLoading) isLoading = true;
      isLoadingMore = false;
      error = null;
    });
    bool isCurrent() => alive() && generation == _generation;
    try {
      final result = await fetch(offset: 0, limit: limit);
      if (!isCurrent()) return;
      update(() {
        if (result['success'] == true) {
          entries = result['entries'] as List<LeaderboardEntry>;
          total = result['total'] as int? ?? entries.length;
        } else {
          error = result['message'] as String? ?? failedMessage();
        }
        isLoading = false;
      });
    } catch (e) {
      if (!isCurrent()) return;
      update(() {
        error = 'Error loading $label: $e';
        isLoading = false;
      });
    }
  }

  /// The next page, appended when it is still this list's.
  Future<void> loadMore(
    RankingFetch fetch, {
    required int limit,
    required void Function(VoidCallback) update,
    required bool Function() alive,
  }) async {
    if (isLoadingMore || entries.length >= total) return;
    final generation = _generation;
    final shown = entries;
    update(() => isLoadingMore = true);
    try {
      final result = await fetch(offset: entries.length, limit: limit);
      // A reload since (or its first page in): this page belongs to another list.
      if (alive() &&
          generation == _generation &&
          identical(shown, entries) &&
          result['success'] == true) {
        final more = result['entries'] as List<LeaderboardEntry>;
        update(() => entries = [...entries, ...more]);
      }
    } catch (_) {
      // A page that fails leaves the list as it was; scrolling again retries.
    } finally {
      // After a reload the flag is the reload's (it reset it).
      if (alive() && generation == _generation) {
        update(() => isLoadingMore = false);
      }
    }
  }
}
