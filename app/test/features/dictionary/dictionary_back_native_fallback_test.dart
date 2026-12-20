import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/domain/grammar_breakdown_models.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_flashcard_face_mode.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/features/shared/domain/user.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import '../../support/pump_app.dart';

void main() {
  Future<int Function()> pumpTurnedCard(
    WidgetTester tester, {
    GrammarBreakdownResult? breakdown,
  }) async {
    final auth = AuthProvider()
      ..debugSetCurrentUserForTest(User(
        id: 1, username: 'tester', email: 'tester@example.com', langNative: 'en',
        langLearning: 'nl', createdAt: '2026-01-01T00:00:00Z',
      ));
    addTearDown(auth.dispose);
    final item = PairedDictionaryItem(conceptId: 42, cards: [
      DictionaryCard(
        id: 1, conceptId: 42, languageCode: 'en', translation: 'house',
        description: 'a building people live in', entryKind: 'word',
      ),
      DictionaryCard(
        id: 2, conceptId: 42, languageCode: 'nl', translation: 'huis',
        entryKind: 'word', grammarBreakdown: breakdown,
      ),
    ]);
    var turns = 0;
    await tester.pumpWidget(localizedApp(
      DictionaryItemWidget(
        item: item,
        sourceLanguageCode: 'en',
        targetLanguageCode: 'nl',
        languageVisibility: const {'en': true, 'nl': true},
        languagesToShow: const ['en', 'nl'],
        allItems: [item],
        showImage: true,
        showConceptInfo: false,
        showActionButtons: false,
        showLongPressActions: true,
        editEnabled: true,
        editDisabledMessage: '',
        onEditPressed: () {},
        learnEnabled: true,
        learnDisabledMessage: '',
        onLearnPressed: () {},
        reportEnabled: true,
        reportDisabledMessage: '',
        onReportPressed: () {},
        useHubScrollableFaces: true,
        flashcardFacePair: DictionaryFlashcardFacePair.learning,
        onPhysicalBackFaceVisibleChanged: (_) => turns++,
      ),
      scrollable: true,
      width: 400,
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ...conceptCardProviders(),
      ],
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('dictionary_face_front_nl_immersion_visible')));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    return () => turns;
  }

  // The nightly jobs make breakdowns for the pairs users have; until then the
  // back shows the native lemma as the front shows the learning one.
  testWidgets('without a breakdown the back shows the native lemma, as the front', (tester) async {
    final turns = await pumpTurnedCard(tester);
    expect(turns(), 1);

    expect(find.widgetWithText(OutlinedButton, 'Generate'), findsNothing);
    expect(find.text('a building people live in').hitTestable(), findsOneWidget,
        reason: 'the native lemma is laid out as on the front, description included');
    expect(find.textContaining('huis').hitTestable(), findsNothing,
        reason: 'no learning row: that is the explanation layout');
  });

  testWidgets('with a breakdown the back explains the learning lemma', (tester) async {
    await pumpTurnedCard(
      tester,
      breakdown: const GrammarBreakdownResult(breakdown: [
        GrammarBreakdownItem(wordGroup: 'Gender', explanation: 'neuter: het huis'),
      ]),
    );

    expect(find.textContaining('neuter: het huis').hitTestable(), findsOneWidget);
    expect(find.text('a building people live in').hitTestable(), findsNothing);
  });
}
