import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/domain/topic.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'cards_screen_harness.dart';

final createTestUser = User(
  id: 7,
  username: 'tester',
  email: 'tester@example.com',
  langNative: 'en',
  langLearning: 'it',
  createdAt: '2026-01-01T00:00:00Z',
);

Topic ownDeck(int id, String name, CardKind kind) => Topic(
      id: id,
      name: name,
      createdByUserId: 7,
      userTopicOwner: true,
      wordType: kind.apiValue,
    );

/// Loads the app's Roboto: the test font is wider and taller and overflows the create card.
Future<void> loadRoboto() async {
  final fonts = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  final loader = FontLoader('Roboto');
  for (final weight in ['Regular', 'Medium', 'Bold']) {
    final bytes = File('$fonts/Roboto-$weight.ttf').readAsBytesSync();
    loader.addFont(Future.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
}

/// Pumps [home] with the providers of the Cards tab, signed in, with one deck of each kind.
Future<CardsScreenHarness> openWithDecks(WidgetTester tester, CardKind kind, Widget home) async {
  final harness = CardsScreenHarness(
    kind: kind,
    user: createTestUser,
    decks: [ownDeck(1, 'My words', CardKind.words), ownDeck(2, 'My sentences', CardKind.sentences)],
  );
  addTearDown(harness.dispose);
  await harness.pump(tester, size: const Size(400, 1400), home: home);
  return harness;
}

/// Ends the frames and timers a test left running.
Future<void> closeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 10));
}
