import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/create/domain/selected_image_data.dart';
import 'package:archipelago/src/features/create/presentation/controllers/create_concept_controller.dart';
import 'package:archipelago/src/features/create/presentation/screens/create_screen.dart';
import 'package:archipelago/src/features/create/presentation/widgets/create_cards_button.dart';
import 'package:archipelago/src/features/create/presentation/widgets/create_selection_card.dart';
import 'package:archipelago/src/features/create/presentation/widgets/create_topic_chips_row.dart';
import 'package:archipelago/src/features/shared/domain/card_kind.dart';
import 'package:archipelago/src/features/shared/providers/pending_cards_refresh_bridge.dart';
import '../../support/cards_screen_harness.dart';
import '../../support/create_harness.dart';
import '../../support/mock_api.dart';

/// A 1x1 image.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

void main() {
  final api = MockApi();

  setUpAll(loadRoboto);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    api.reset();
  });

  Future<CardsScreenHarness> openCreate(WidgetTester tester, CardKind kind) =>
      openWithDecks(tester, kind, Scaffold(body: GenerateFlashcardsScreen(kind: kind)));

  Future<void> createCard(WidgetTester tester) async {
    // A card needs a caption and an image.
    final card = tester.widget<CreateSelectionCard>(find.byType(CreateSelectionCard));
    card.controller.setSlotImage(0, SelectedImageData(bytes: _png, filename: 'cane.png'));
    card.termController.text = 'cane';
    await tester.pump();
    await tester.ensureVisible(find.byType(CreateCardsButton));
    await tester.tap(find.byType(CreateCardsButton));
    await pumpHubFrames(tester);
  }

  for (final kind in CardKind.values) {
    testWidgets('Create of ${kind.name} offers its own decks and makes a card of its kind', (tester) async {
      final harness = await openCreate(tester, kind);
      final registered = <CardKind>[];
      harness.pendingCardsRefresh.attach(
        kind,
        PendingCardsListCallbacks(
          onConceptReady: (_) async {},
          onConceptPartialUpdate: (_) async {},
          onRegisterPendingChrome: (chrome) => registered.add(chrome.kind),
          onCardsMoved: () async {},
        ),
      );

      // The field asks for what the subject's cards are.
      final field = find.descendant(of: find.byType(CreateSelectionCard), matching: find.byType(TextField)).first;
      expect(
        tester.widget<TextField>(field).decoration?.labelText,
        kind == CardKind.words ? 'Word' : 'Sentence',
      );

      final chips = tester.widget<CreateTopicChipsRow>(find.byType(CreateTopicChipsRow));
      expect(chips.topics.map((t) => t.name), [kind == CardKind.words ? 'My words' : 'My sentences']);

      await createCard(tester);

      expect(api.bodiesTo('/concepts/generate-only').single['kind'], kind.apiValue);
      expect(registered, [kind], reason: 'a card without a deck is pending in the list of its subject');
      await closeApp(tester);
    });
  }

  testWidgets('a card that is done with no list attached is not left being processed', (tester) async {
    // Card setup fails at once here (the API has no lemma route), before the card is registered.
    final harness = await openCreate(tester, CardKind.words);

    await createCard(tester);

    expect(harness.cardProcessing.chromeFor(99), isNotNull);
    expect(harness.cardProcessing.isBeingProcessed(99), isFalse);
    await closeApp(tester);
  });
}
