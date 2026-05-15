import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/domain/paired_dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_flashcard_face_mode.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_item.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/language_lemma_widget.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('reproduction face hides description, IPA, and example',
      (tester) async {
    const descOnlyOnNative = 'Native description for tests';
    const ipaOnlyOnNative = 'ˈtestɪŋ';
    const exampleOnlyOnNative = 'Example sentence on native.';

    final nativeCard = DictionaryCard(
      id: 1,
      conceptId: 42,
      languageCode: 'en',
      translation: 'house',
      description: descOnlyOnNative,
      ipa: ipaOnlyOnNative,
      entryKind: 'phrase',
      lemmaWord: DictionaryCardLemmaWord(
        exampleSentence: exampleOnlyOnNative,
      ),
    );
    final learningCard = DictionaryCard(
      id: 2,
      conceptId: 42,
      languageCode: 'nl',
      translation: 'huis',
    );

    final item = PairedDictionaryItem(
      conceptId: 42,
      cards: [nativeCard, learningCard],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Provider<AuthProvider?>.value(
            value: null,
            child: SingleChildScrollView(
              child: SizedBox(
                width: 400,
                child: DictionaryItemWidget(
                item: item,
                sourceLanguageCode: 'en',
                targetLanguageCode: 'nl',
                languageVisibility: const {'en': true, 'nl': true},
                languagesToShow: const ['nl', 'en'],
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
                flashcardFacePair: DictionaryFlashcardFacePair.testing,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final reproFinder = find.byKey(
      const ValueKey<String>('dictionary_lemma_repro_front_en_1'),
    );
    expect(reproFinder, findsWidgets);
    for (final lemma in tester.widgetList<LanguageLemmaWidget>(reproFinder)) {
      expect(lemma.showDescription, isFalse);
      expect(lemma.showIpa, isFalse);
      expect(lemma.showExtraInfo, isFalse);
    }

    expect(find.text(descOnlyOnNative), findsNothing);
    expect(find.text(ipaOnlyOnNative), findsNothing);
    expect(find.text(exampleOnlyOnNative), findsNothing);
  });

  testWidgets('reproduction face shows only default native script row',
      (tester) async {
    const kanjiText = '猫';
    const latinText = 'neko';

    final nativeCard = DictionaryCard(
      id: 1,
      conceptId: 42,
      languageCode: 'ja',
      translation: latinText,
      entryKind: 'word',
      scriptTexts: [
        DictionaryCardScriptText(
          scriptCode: 'jpan',
          scriptName: 'Japanese',
          scriptType: 'native',
          isDefault: true,
          learningOrder: 1,
          text: kanjiText,
        ),
        DictionaryCardScriptText(
          scriptCode: 'latn',
          scriptName: 'Latin',
          scriptType: 'romanization',
          isDefault: false,
          learningOrder: 2,
          text: latinText,
        ),
      ],
    );
    final learningCard = DictionaryCard(
      id: 2,
      conceptId: 42,
      languageCode: 'nl',
      translation: 'kat',
      entryKind: 'word',
    );

    final item = PairedDictionaryItem(
      conceptId: 42,
      cards: [nativeCard, learningCard],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Provider<AuthProvider?>.value(
            value: null,
            child: SingleChildScrollView(
              child: SizedBox(
                width: 400,
                child: DictionaryItemWidget(
                  item: item,
                  sourceLanguageCode: 'ja',
                  targetLanguageCode: 'nl',
                  languageVisibility: const {'ja': true, 'nl': true},
                  languagesToShow: const ['nl', 'ja'],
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
                  flashcardFacePair: DictionaryFlashcardFacePair.testing,
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    final reproFinder = find.byKey(
      const ValueKey<String>('dictionary_lemma_repro_front_ja_1'),
    );
    expect(reproFinder, findsWidgets);
    for (final lemma in tester.widgetList<LanguageLemmaWidget>(reproFinder)) {
      expect(lemma.showOnlyDefaultScript, isTrue);
    }

    final plainTexts = tester
        .widgetList<RichText>(find.byType(RichText))
        .map((widget) => widget.text.toPlainText())
        .toList(growable: false);
    expect(plainTexts.any((text) => text.contains(kanjiText)), isTrue);
    expect(plainTexts.any((text) => text.contains('·') && text.contains(latinText)),
        isFalse);
  });
}
