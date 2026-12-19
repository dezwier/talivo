import 'dart:async';

import 'package:archipelago/src/features/community/domain/leaderboard_entry.dart';
import 'package:archipelago/src/features/community/presentation/widgets/ranking_pages.dart';
import 'package:flutter_test/flutter_test.dart';

LeaderboardEntry _entry(int rank) => LeaderboardEntry.fromJson({
      'user': {
        'id': rank,
        'username': 'u$rank',
        'lang_native': 'en',
        'lang_learning': 'nl',
        'created_at': '2026-01-01T00:00:00Z',
      },
      'count': 10 - rank,
      'rank': rank,
    });

Map<String, dynamic> _page(List<int> ranks, {int total = 10}) =>
    {'success': true, 'entries': ranks.map(_entry).toList(), 'total': total};

void main() {
  test('a first page that answers after a newer reload is dropped', () async {
    final list = RankingPages('learning words');
    final week = Completer<Map<String, dynamic>>();
    final month = Completer<Map<String, dynamic>>();
    void update(void Function() f) => f();

    final first = list.reload(
        ({required offset, required limit}) => week.future,
        limit: 5,
        showLoading: true,
        update: update,
        alive: () => true,
        failedMessage: () => 'x');
    final second = list.reload(
        ({required offset, required limit}) => month.future,
        limit: 5,
        showLoading: true,
        update: update,
        alive: () => true,
        failedMessage: () => 'x');

    month.complete(_page([1, 2]));
    await second;
    week.complete(_page([7, 8, 9]));
    await first;

    expect(list.entries.map((e) => e.rank), [1, 2]);
    expect(list.isLoading, isFalse);
  });

  test('a next page that answers after a reload does not join the new list',
      () async {
    final list = RankingPages('graduated');
    void update(void Function() f) => f();
    await list.reload(
        ({required offset, required limit}) async => _page([1, 2]),
        limit: 2,
        showLoading: true,
        update: update,
        alive: () => true,
        failedMessage: () => 'x');

    final more = Completer<Map<String, dynamic>>();
    final loadingMore = list.loadMore(
        ({required offset, required limit}) => more.future,
        limit: 2,
        update: update,
        alive: () => true);
    await list.reload(({required offset, required limit}) async => _page([5]),
        limit: 2,
        showLoading: false,
        update: update,
        alive: () => true,
        failedMessage: () => 'x');
    more.complete(_page([3, 4]));
    await loadingMore;

    expect(list.entries.map((e) => e.rank), [5]);
    expect(list.isLoadingMore, isFalse);
  });
}
