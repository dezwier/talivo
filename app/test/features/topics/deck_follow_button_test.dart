import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/deck_follow_button.dart';

import '../../support/pump_app.dart';

Topic _deck({bool locked = false, int followers = 12}) => Topic(
      id: 7,
      name: 'A1.2 Vocab',
      createdByUserId: 1,
      visibility: 'public',
      wordType: 'words',
      locked: locked,
      subscribedCount: followers,
    );

Future<void> _pump(WidgetTester tester, Topic topic, bool following) =>
    pumpLocalizedApp(
      tester,
      Center(
        child: DeckFollowButton(
          topic: topic,
          isFollowing: following,
          onTopicUpdated: (_) {},
        ),
      ),
    );

void main() {
  testWidgets('a deck not followed: a plus and its follower count',
      (tester) async {
    await _pump(tester, _deck(), false);
    expect(find.byIcon(Icons.add_rounded), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
  });

  testWidgets('a followed deck: a check and its follower count',
      (tester) async {
    await _pump(tester, _deck(followers: 60), true);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    expect(find.text('60'), findsOneWidget);
  });

  testWidgets('a locked pack not followed shows the lock', (tester) async {
    await _pump(tester, _deck(locked: true), false);
    expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
  });

  testWidgets('the toggle has the same width with 0 or 1000 followers, and a 44 pt tap height',
      (tester) async {
    await _pump(tester, _deck(followers: 0), false);
    final small = tester.getSize(find.byType(DeckFollowButton));
    await _pump(tester, _deck(followers: 1000), true);
    final large = tester.getSize(find.byType(DeckFollowButton));
    expect(small.width, large.width);
    expect(small.height, greaterThanOrEqualTo(44));
  });

  test('follower counts stay short', () {
    expect(compactCount(0), '0');
    expect(compactCount(999), '999');
    expect(compactCount(1000), '1k');
    expect(compactCount(1250), '1.2k');
    expect(compactCount(12500), '12k');
  });
}
