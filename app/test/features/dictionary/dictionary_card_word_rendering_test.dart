import 'dart:math' as math;

import 'package:archipelago/src/common_widgets/lemma_audio_player.dart';
import 'package:archipelago/src/features/dictionary/domain/dictionary_card.dart';
import 'package:archipelago/src/features/dictionary/domain/grammar_breakdown_models.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/common/dictionary_back_grammar_section.dart';
import 'package:archipelago/src/features/dictionary/presentation/widgets/concept_drawer/language_lemma_widget.dart';
import 'package:archipelago/src/utils/script_aware_text_spans.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../support/pump_app.dart';

List<String> _richTextPlainTexts(WidgetTester tester) {
  return tester
      .widgetList<RichText>(find.byType(RichText))
      .map((widget) => widget.text.toPlainText())
      .toList(growable: false);
}

void main() {
  group('DictionaryCard.fromJson', () {
    test('parses entry_kind and lemma_word payload', () {
      final card = DictionaryCard.fromJson({
        'id': 10,
        'concept_id': 2,
        'language_code': 'nl',
        'translation': 'huis',
        'description': 'A house.',
        'entry_kind': 'word',
        'lemma_word': {
          'pos': 'noun',
          'gender': 'neuter',
          'article': 'het',
          'example_sentence': 'Het huis is groot.',
        },
      });

      expect(card.entryKind, 'word');
      expect(card.lemmaWord, isNotNull);
      expect(card.lemmaWord!.gender, 'neuter');
      expect(card.lemmaWord!.article, 'het');
      expect(card.lemmaWord!.pos, 'noun');
      expect(card.lemmaWord!.exampleSentence, 'Het huis is groot.');
    });

    test('server placement overrides the legacy Lithuanian fallback', () {
      DictionaryCard parse(String code, bool back) => DictionaryCard.fromJson({
            'id': 5,
            'concept_id': 6,
            'language_code': code,
            'translation': 'test',
            'entry_kind': 'word',
            'variant_in_breakdown': back,
            'lemma_word': {
              'pos': 'verb',
              'variant_kind': 'perfective',
              'variant_text': 'pair',
            },
          });
      expect(parse('lt', false).variantInBreakdown, isFalse);
      expect(parse('ru', true).variantInBreakdown, isTrue);
    });

    test('synthesizes script_texts from lemma script_name when rows lack text',
        () {
      final card = DictionaryCard.fromJson({
        'id': 1,
        'concept_id': 2,
        'language_code': 'ja',
        'translation': 'こんにちは',
        'script_texts': <Map<String, dynamic>>[],
        'script_name': 'Kanji',
        'script_code': 'kanji',
        'learning_font_size': 1.33,
      });
      expect(card.scriptTexts, hasLength(1));
      expect(card.scriptTexts.single.text, 'こんにちは');
      expect(card.scriptTexts.single.scriptName, 'Kanji');
      expect(card.scriptTexts.single.scriptCode, 'kanji');
      expect(card.scriptTexts.single.learningFontSize, closeTo(1.33, 0.0001));
      const base = TextStyle(fontSize: 20);
      final spans = textSpansForSingleScriptPhrase(
        'こんにちは',
        base,
        scriptName: card.scriptTexts.single.scriptName,
        scriptCode: card.scriptTexts.single.scriptCode,
        learningFontSizeFromApi: card.scriptTexts.single.learningFontSize,
      );
      expect(
        spans.single.style?.fontSize,
        closeTo(20 * 1.33, 0.01),
      );
    });
  });

  group('lemmaJsonIpaAndWordMetadataLine', () {
    test('joins IPA and word metadata like dictionary title row', () {
      final line = lemmaJsonIpaAndWordMetadataLine(
        {
          'entry_kind': 'word',
          'language_code': 'nl',
          'ipa': 'ɦœys',
          'lemma_word': {
            'pos': 'noun',
            'gender': 'neuter',
            'article': 'het',
          },
        },
        showGender: true,
        showArticle: true,
      );
      expect(line, '/ɦœys/ · n. · het · zelfstandig naamwoord');
    });

    test('shows the POS in the language of the lemma', () {
      final line = lemmaJsonIpaAndWordMetadataLine(
        {
          'entry_kind': 'word',
          'language_code': 'lt',
          'lemma_word': {
            'pos': 'verb',
            'details': {'present_3': 'valgo', 'past_3': 'valgė'},
          },
        },
        showGender: false,
        showArticle: false,
      );
      expect(line, 'veiksmažodis · valgo, valgė');
    });

    test('names the POS in the lemma language, else in English', () {
      String? line(String code, String pos) => lemmaJsonIpaAndWordMetadataLine(
            {
              'entry_kind': 'word',
              'language_code': code,
              'lemma_word': {'pos': pos},
            },
            showGender: false,
            showArticle: false,
          );
      expect(line('nl', 'noun'), 'zelfstandig naamwoord');
      expect(line('nd', 'noun'), 'zelfstandig naamwoord');
      expect(line('br', 'verb'), 'verbo');
      expect(line('us', 'noun'), 'noun');
      expect(line('xl', 'verb'), 'verbo');
      expect(line('bs', 'noun'), 'imenica');
      expect(line('bs', 'modal verb'), 'glagol');
      expect(line('eg', 'noun'), 'اسم');
      expect(line('bs', 'classifier'), 'classifier');
      expect(line('hv', 'noun'), 'noun');
      expect(line('', 'noun'), 'noun');
    });

    test('renders Lithuanian noun forms in the supplied order', () {
      final line = lemmaJsonIpaAndWordMetadataLine(
        {
          'entry_kind': 'word',
          'language_code': 'lt',
          'lemma_word': {
            'pos': 'noun',
            'gender': 'masculine',
            'details': {'genitive_singular': 'šuns', 'nominative_plural': 'šunys'},
          },
        },
        showGender: true,
        showArticle: false,
      );
      expect(line, 'm. · daiktavardis · šuns, šunys');
    });

    test('shows IPA only for non-word entries', () {
      final line = lemmaJsonIpaAndWordMetadataLine(
        {
          'entry_kind': 'phrase',
          'ipa': 'həˈloʊ',
          'lemma_word': {'pos': 'noun'},
        },
        showGender: true,
        showArticle: true,
      );
      expect(line, '/həˈloʊ/');
    });
  });

  group('LanguageLemmaWidget word rendering', () {
    testWidgets('shows IPA metadata line and example below description',
        (tester) async {
      final card = DictionaryCard(
        id: 1,
        conceptId: 2,
        languageCode: 'nl',
        translation: 'huis',
        ipa: 'ɦœys',
        description: 'A building for people.',
        entryKind: 'word',
        lemmaWord: DictionaryCardLemmaWord(
          pos: 'noun',
          gender: 'neuter',
          article: 'het',
          exampleSentence: 'Het huis is groot.',
        ),
      );

      await pumpLocalizedApp(
        tester,
        LanguageLemmaWidget(
          card: card,
          languageCode: 'nl',
          showAudio: false,
        ),
      );

      final plainTexts = _richTextPlainTexts(tester);
      expect(
        plainTexts.any((text) => text.contains('Huis')),
        isTrue,
      );
      expect(find.text('/ɦœys/ · n. · het · zelfstandig naamwoord'), findsOneWidget);
      expect(find.text('A building for people.'), findsOneWidget);
      final exampleTextFinder = find.text('Het huis is groot.');
      expect(exampleTextFinder, findsOneWidget);
      final exampleTextWidget = tester.widget<Text>(exampleTextFinder);
      expect(exampleTextWidget.style?.fontStyle, FontStyle.italic);

      final descriptionTop =
          tester.getTopLeft(find.text('A building for people.')).dy;
      final exampleTop = tester.getTopLeft(exampleTextFinder).dy;
      expect(exampleTop, greaterThan(descriptionTop));
    });

    testWidgets('shows the second form with its label under the headword',
        (tester) async {
      final card = DictionaryCard.fromJson({
        'id': 3,
        'concept_id': 4,
        'language_code': 'lt',
        'translation': 'eiti',
        'ipa': 'ɛɪtʲɪ',
        'entry_kind': 'word',
        'lemma_word': {
          'pos': 'verb',
          'details': {'present_3': 'eina', 'past_3': 'ėjo'},
          'variant_kind': 'vehicle',
          'variant_text': 'važiuoti',
        },
      });
      expect(card.lemmaWord!.variantKind, 'vehicle');

      await pumpLocalizedApp(
        tester,
        LanguageLemmaWidget(
          card: card,
          languageCode: 'lt',
          showAudio: false,
        ),
      );

      expect(find.text('/ɛɪtʲɪ/ · veiksmažodis · eina, ėjo'), findsOneWidget);
      expect(find.text('transportu: važiuoti'), findsOneWidget);
    });

    testWidgets('Lithuanian aspect belongs in notes, preserving principal forms',
        (tester) async {
      final card = DictionaryCard.fromJson({
        'id': 5,
        'concept_id': 6,
        'language_code': 'lt',
        'translation': 'Valgyti',
        'entry_kind': 'word',
        'lemma_word': {
          'pos': 'verb',
          'details': {'present_3': 'valgo', 'past_3': 'valgė'},
          'variant_kind': 'perfective',
          'variant_text': 'suvalgyti',
        },
        'grammar_breakdown': {
          'breakdown': [
            {'feature': 'Usage', 'explanation': 'Valgyti means to eat.'},
          ],
        },
      });
      await pumpLocalizedApp(
        tester,
        LanguageLemmaWidget(card: card, languageCode: 'lt', showAudio: false),
      );
      expect(find.text('veiksmažodis · valgo, valgė'), findsOneWidget);
      expect(find.textContaining('suvalgyti'), findsNothing);

      Widget back([GrammarBreakdownResult? updated]) =>
          DictionaryBackGrammarSection(
            learningCard: card,
            optimisticBreakdown: updated,
            onBreakdownGenerated: (_, __) {},
            onRefreshConcept: () async {},
          );
      await pumpLocalizedApp(tester, back());
      expect(find.text('Valgyti → suvalgyti'), findsOneWidget);
      expect(card.grammarBreakdown!.breakdown, hasLength(1));

      const updated = GrammarBreakdownResult(breakdown: [
        GrammarBreakdownItem(
          wordGroup: 'Aspect',
          explanation: 'Suvalgyti means to eat something up.',
        ),
      ]);
      await pumpLocalizedApp(tester, back(updated));
      expect(find.text('Valgyti → suvalgyti'), findsNothing);
      expect(find.text('Suvalgyti means to eat something up.'), findsOneWidget);
    });

    testWidgets('Russian perfective stays under the headword', (tester) async {
      final card = DictionaryCard(
        id: 8,
        conceptId: 9,
        languageCode: 'ru',
        translation: 'писать',
        entryKind: 'word',
        lemmaWord: DictionaryCardLemmaWord(
          pos: 'verb',
          variantKind: 'perfective',
          variantText: 'написать',
        ),
      );
      await pumpLocalizedApp(
        tester,
        LanguageLemmaWidget(card: card, languageCode: 'ru', showAudio: false),
      );
      expect(find.text('→ написать'), findsOneWidget);
    });

    test('drops a variant without text or with an unknown kind', () {
      final noText = DictionaryCardLemmaWord.fromJsonNullable(
          {'pos': 'noun', 'variant_kind': 'feminine', 'variant_text': ' '});
      expect(noText!.variantKind, isNull);
      expect(noText.variantText, isNull);
    });

    testWidgets('sentence-cases every displayed script line', (tester) async {
      final card = DictionaryCard(
        id: 2,
        conceptId: 3,
        languageCode: 'ja',
        translation: 'neko',
        entryKind: 'word',
        scriptTexts: [
          DictionaryCardScriptText(
            scriptCode: 'jpan',
            scriptName: 'Japanese',
            scriptType: 'native',
            isDefault: true,
            learningOrder: 1,
            text: 'ねこ',
          ),
          DictionaryCardScriptText(
            scriptCode: 'latn',
            scriptName: 'Latin',
            scriptType: 'romanization',
            isDefault: false,
            learningOrder: 2,
            text: 'neko',
          ),
        ],
      );

      await pumpLocalizedApp(
        tester,
        LanguageLemmaWidget(
          card: card,
          languageCode: 'ja',
          showAudio: false,
          showDescription: false,
          showExtraInfo: false,
        ),
      );

      final plainTexts = _richTextPlainTexts(tester);
      expect(
        plainTexts.any((text) => text.contains('ねこ') && text.contains('Neko')),
        isTrue,
      );
      expect(
        plainTexts.any((text) => text.contains('·  neko')),
        isFalse,
      );
    });

    testWidgets('isolates each script so an Arabizi digit stays with its word',
        (tester) async {
      final title = await _pumpWordScripts(
        tester,
        nativeText: 'عيش',
        latinText: '3eesh',
        width: 800,
        languageCode: 'arz',
        nativeScriptCode: 'arab',
      );

      // Without isolates the "3" joins the Arabic run and shows as "3 · عيش eesh".
      expect(title.contains('\u2068عيش\u2069'), isTrue);
      expect(title.contains('\u20683eesh\u2069'), isTrue);
    });

    testWidgets('keeps no room for a speaker the language cannot play',
        (tester) async {
      await pumpLocalizedApp(
        tester,
        LanguageLemmaWidget(
          card: DictionaryCard(
            id: 5,
            conceptId: 6,
            languageCode: 'kk',
            translation: 'автокөлік',
            entryKind: 'word',
          ),
          languageCode: 'kk',
          inlineLemmaAudioAfterTitle: true,
          showDescription: false,
          showExtraInfo: false,
        ),
        providers: conceptCardProviders(),
      );

      expect(find.byType(LemmaAudioPlayer), findsNothing);
    });

    testWidgets('a centred title centres its words, not the flag beside them',
        (tester) async {
      await pumpLocalizedApp(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 400,
            child: LanguageLemmaWidget(
              card: DictionaryCard(
                id: 7,
                conceptId: 8,
                languageCode: 'kk',
                translation: 'автокөлік',
                entryKind: 'word',
                scriptTexts: [
                  DictionaryCardScriptText(
                    scriptCode: 'cyrl',
                    scriptName: 'Cyrillic',
                    scriptType: 'native',
                    isDefault: true,
                    learningOrder: 1,
                    text: 'автокөлік',
                  ),
                  DictionaryCardScriptText(
                    scriptCode: 'latn',
                    scriptName: 'Latin',
                    scriptType: 'romanization',
                    isDefault: false,
                    learningOrder: 2,
                    text: 'avtokölik',
                  ),
                ],
              ),
              languageCode: 'kk',
              centeredLayout: true,
              forceSecondaryOnNewLine: true,
              inlineLemmaAudioAfterTitle: true,
              showDescription: false,
              showExtraInfo: false,
            ),
          ),
        ),
        providers: conceptCardProviders(),
      );

      final paragraph = tester
          .renderObjectList<RenderParagraph>(find.byType(RichText))
          .firstWhere((p) => p.text.toPlainText().contains('Автокөлік'));
      final plain = paragraph.text.toPlainText();
      double centreOf(String word) {
        final start = plain.indexOf(word);
        final boxes = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: start, extentOffset: start + word.length),
        );
        final left = boxes.map((b) => b.left).reduce(math.min);
        final right = boxes.map((b) => b.right).reduce(math.max);
        return paragraph.localToGlobal(Offset((left + right) / 2, 0)).dx;
      }

      expect(centreOf('Автокөлік'), closeTo(200, 1));
      expect(centreOf('Avtokölik'), closeTo(200, 1));
    });

    testWidgets('keeps word scripts on one line with a dot when they fit',
        (tester) async {
      final title = await _pumpWordScripts(
        tester,
        nativeText: 'ねこ',
        latinText: 'neko',
        width: 800,
      );

      expect(title.contains('ねこ'), isTrue);
      expect(title.contains('Neko'), isTrue);
      expect(title.contains('·'), isTrue);
      expect(title.contains('\n'), isFalse);
      expect(
        tester
            .widgetList<RichText>(find.byType(RichText))
            .any((widget) => widget.overflow == TextOverflow.ellipsis),
        isFalse,
      );
    });

    testWidgets('stacks word scripts on new lines instead of ellipsizing',
        (tester) async {
      final title = await _pumpWordScripts(
        tester,
        nativeText: 'あいうえおかきくけこさしすせそ',
        latinText: 'aiueokakikukekosashisuseso',
        width: 160,
      );

      expect(title.contains('あいうえおかきくけこさしすせそ'), isTrue);
      expect(title.contains('Aiueokakikukekosashisuseso'), isTrue);
      expect(title.contains('\n'), isTrue);
      expect(title.contains('·'), isFalse);
      expect(
        tester
            .widgetList<RichText>(find.byType(RichText))
            .any((widget) => widget.overflow == TextOverflow.ellipsis),
        isFalse,
      );
    });
  });
}

Future<String> _pumpWordScripts(
  WidgetTester tester, {
  required String nativeText,
  required String latinText,
  required double width,
  String languageCode = 'ja',
  String nativeScriptCode = 'jpan',
}) async {
  final card = DictionaryCard(
    id: 3,
    conceptId: 4,
    languageCode: languageCode,
    translation: latinText,
    entryKind: 'word',
    scriptTexts: [
      DictionaryCardScriptText(
        scriptCode: nativeScriptCode,
        scriptName: 'Native',
        scriptType: 'native',
        isDefault: true,
        learningOrder: 1,
        text: nativeText,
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

  await pumpLocalizedApp(
    tester,
    Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: width,
        height: 400,
        child: LanguageLemmaWidget(
          card: card,
          languageCode: languageCode,
          showAudio: false,
          showDescription: false,
          showExtraInfo: false,
        ),
      ),
    ),
  );

  return _richTextPlainTexts(tester).firstWhere(
    (text) => text.contains(nativeText),
    orElse: () => '',
  );
}
