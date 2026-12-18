import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/topics/presentation/widgets/deck_follow_button.dart';

import '../../support/pump_app.dart';

Topic _deck({bool locked = false}) => Topic(
      id: 7,
      name: 'A1.2 Vocab',
      createdByUserId: 1,
      visibility: 'public',
      wordType: 'words',
      locked: locked,
    );

void main() {
  testWidgets('a deck not followed offers Follow', (tester) async {
    await pumpLocalizedApp(
      tester,
      DeckFollowButton(topic: _deck(), isFollowing: false, onTopicUpdated: (_) {}),
    );
    expect(find.text('Follow'), findsOneWidget);
    expect(find.byIcon(Icons.add_rounded), findsOneWidget);
  });

  testWidgets('a followed deck says Following', (tester) async {
    await pumpLocalizedApp(
      tester,
      DeckFollowButton(topic: _deck(), isFollowing: true, onTopicUpdated: (_) {}),
    );
    expect(find.text('Following'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
  });

  testWidgets('a locked pack not followed shows the lock', (tester) async {
    await pumpLocalizedApp(
      tester,
      DeckFollowButton(topic: _deck(locked: true), isFollowing: false, onTopicUpdated: (_) {}),
    );
    expect(find.byIcon(Icons.lock_outline_rounded), findsOneWidget);
  });
}
