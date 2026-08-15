import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_flashcard_face_mode.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/languages_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Lesson exercises put the card in a bounded [Expanded] region (see
/// [ClozeExercisePhaseLayout]). The shell must size to content, not leftover
/// viewport height — otherwise the first card is too tall and will not flip.
Widget _wrapLessonBoundedCard(Widget child) {
  return MaterialApp(
    home: Scaffold(
      body: MultiProvider(
        providers: [
          Provider<AuthProvider?>.value(value: null),
          ChangeNotifierProvider<LanguagesProvider>(
            create: (_) => LanguagesProvider(),
          ),
        ],
        child: SizedBox(
          width: 400,
          height: 800,
          child: Column(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: SizedBox(width: 400, child: child),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

DictionaryItemWidget _lessonDiscoveryCard({
  required PairedDictionaryItem item,
  ValueChanged<bool>? onPhysicalBackFaceVisibleChanged,
}) {
  return DictionaryItemWidget(
    item: item,
    sourceLanguageCode: 'en',
    targetLanguageCode: 'nl',
    languageVisibility: const {'en': true, 'nl': true},
    languagesToShow: const ['en', 'nl'],
    allItems: [item],
    showImage: false,
    showConceptInfo: false,
    showActionButtons: false,
    showLongPressActions: false,
    editEnabled: false,
    editDisabledMessage: '',
    onEditPressed: () {},
    learnEnabled: false,
    learnDisabledMessage: '',
    onLearnPressed: () {},
    reportEnabled: false,
    reportDisabledMessage: '',
    onReportPressed: () {},
    useHubScrollableFaces: true,
    flashcardFacePair: DictionaryFlashcardFacePair.learning,
    cardOuterPaddingOverride: const EdgeInsets.only(bottom: 10),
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

  testWidgets(
    'lesson-bounded hub card stays compact and still flips on tap',
    (tester) async {
      var backVisible = false;
      await tester.pumpWidget(
        _wrapLessonBoundedCard(
          _lessonDiscoveryCard(
            item: item,
            onPhysicalBackFaceVisibleChanged: (visible) {
              backVisible = visible;
            },
          ),
        ),
      );
      await tester.pump();
      await tester.pump();

      const frontFaceKey = ValueKey<String>(
        'dictionary_face_front_nl_immersion_visible',
      );
      expect(find.byKey(frontFaceKey), findsOneWidget);
      final faceHeight = tester.getSize(find.byKey(frontFaceKey)).height;
      expect(faceHeight, greaterThan(0));
      expect(faceHeight, lessThan(400),
          reason: 'card must not stretch to the 800px Expanded region');

      await tester.tap(find.byKey(frontFaceKey));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();

      expect(backVisible, isTrue);
    },
  );
}
