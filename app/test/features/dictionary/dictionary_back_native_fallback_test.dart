import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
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
  // The turn's spring wobbles for about 2 s after the card has landed; a lifted
  // (turning) card ignores taps, so Generate must work once the card looks still.
  testWidgets('Generate on the back works right after the card turned', (tester) async {
    final auth = AuthProvider()
      ..debugSetCurrentUserForTest(User(
        id: 1, username: 'tester', email: 'tester@example.com', langNative: 'en',
        createdAt: '2026-01-01T00:00:00Z',
      ));
    addTearDown(auth.dispose);
    final item = PairedDictionaryItem(conceptId: 42, cards: [
      DictionaryCard(id: 1, conceptId: 42, languageCode: 'en', translation: 'house', entryKind: 'word'),
      DictionaryCard(id: 2, conceptId: 42, languageCode: 'nl', translation: 'huis', entryKind: 'word'),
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
    for (var i = 0; i < 18; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(turns, 1);

    final generate = find.widgetWithText(OutlinedButton, 'Generate').hitTestable();
    expect(generate, findsOneWidget, reason: 'the turned card should take taps by now');
    await tester.tap(generate);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(turns, 1, reason: 'the tap turned the card back');
  });
}
