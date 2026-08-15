import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_flashcard_face_mode.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item/dictionary_item_image_action_overlay.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      body: MultiProvider(
        providers: [
          Provider<AuthProvider?>.value(value: null),
          ChangeNotifierProvider<LanguagesProvider>(
            create: (_) => LanguagesProvider(),
          ),
        ],
        child: SingleChildScrollView(
          child: SizedBox(width: 400, child: child),
        ),
      ),
    ),
  );
}

DictionaryItemWidget _card({
  required PairedDictionaryItem item,
  required VoidCallback onEditPressed,
  required VoidCallback onReportPressed,
  ValueChanged<bool>? onPhysicalBackFaceVisibleChanged,
}) {
  return DictionaryItemWidget(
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
    onEditPressed: onEditPressed,
    learnEnabled: true,
    learnDisabledMessage: '',
    onLearnPressed: () {},
    reportEnabled: true,
    reportDisabledMessage: '',
    onReportPressed: onReportPressed,
    useHubScrollableFaces: true,
    flashcardFacePair: DictionaryFlashcardFacePair.learning,
    onPhysicalBackFaceVisibleChanged: onPhysicalBackFaceVisibleChanged,
  );
}

void main() {
  final item = PairedDictionaryItem(
    conceptId: 42,
    cards: [
      DictionaryCard(
        id: 1,
        conceptId: 42,
        languageCode: 'en',
        translation: 'house',
        entryKind: 'word',
      ),
      DictionaryCard(
        id: 2,
        conceptId: 42,
        languageCode: 'nl',
        translation: 'huis',
        entryKind: 'word',
      ),
    ],
  );

  Future<void> showOverlay(WidgetTester tester) async {
    await tester.longPress(find.byType(DictionaryItemWidget));
    await tester.pumpAndSettle();
    expect(
      find.byKey(DictionaryItemImageActionOverlay.editActionKey),
      findsOneWidget,
    );
  }

  testWidgets('tapping settings on the front face opens edit, not report',
      (tester) async {
    var editCount = 0;
    var reportCount = 0;
    await tester.pumpWidget(
      _wrap(
        _card(
          item: item,
          onEditPressed: () => editCount++,
          onReportPressed: () => reportCount++,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await showOverlay(tester);

    await tester
        .tap(find.byKey(DictionaryItemImageActionOverlay.editActionKey));
    await tester.pumpAndSettle();

    expect(editCount, 1);
    expect(reportCount, 0);
  });

  testWidgets('long-pressing settings on the front face opens edit, not report',
      (tester) async {
    var editCount = 0;
    var reportCount = 0;
    await tester.pumpWidget(
      _wrap(
        _card(
          item: item,
          onEditPressed: () => editCount++,
          onReportPressed: () => reportCount++,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await showOverlay(tester);

    await tester.longPress(
      find.byKey(DictionaryItemImageActionOverlay.editActionKey),
    );
    await tester.pumpAndSettle();

    expect(editCount, 1);
    expect(reportCount, 0);
  });

  testWidgets('tapping settings on the back face opens edit, not report',
      (tester) async {
    var editCount = 0;
    var reportCount = 0;
    var backVisible = false;
    await tester.pumpWidget(
      _wrap(
        _card(
          item: item,
          onEditPressed: () => editCount++,
          onReportPressed: () => reportCount++,
          onPhysicalBackFaceVisibleChanged: (visible) {
            backVisible = visible;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    const frontFaceKey = ValueKey<String>(
      'dictionary_face_front_nl_immersion_visible',
    );
    await tester.tap(find.byKey(frontFaceKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(backVisible, isTrue);

    await showOverlay(tester);

    await tester
        .tap(find.byKey(DictionaryItemImageActionOverlay.editActionKey));
    await tester.pumpAndSettle();

    expect(editCount, 1);
    expect(reportCount, 0);
  });
}
