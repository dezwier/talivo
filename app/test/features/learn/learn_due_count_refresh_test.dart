import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/presentation/learn_due_count_refresh.dart';

void main() {
  final now = DateTime(2026, 9, 5, 22, 0);

  test('no next review means no scheduled refresh', () {
    expect(
      delayUntilDueCountRefresh(now: now, firstNextReviewAt: null),
      isNull,
    );
  });

  test('past or present next review asks for an immediate refresh', () {
    expect(
      delayUntilDueCountRefresh(now: now, firstNextReviewAt: now),
      Duration.zero,
    );
    expect(
      delayUntilDueCountRefresh(
        now: now,
        firstNextReviewAt: now.subtract(const Duration(minutes: 2)),
      ),
      Duration.zero,
    );
  });

  test('future next review waits until shortly after that instant', () {
    expect(
      delayUntilDueCountRefresh(
        now: now,
        firstNextReviewAt: now.add(const Duration(minutes: 5)),
      ),
      const Duration(minutes: 5, seconds: 1),
    );
  });
}
