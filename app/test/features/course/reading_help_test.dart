import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/controllers/reading_help_controller.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/reading_help.dart';
import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_flip_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_question_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lfd_sounds/lfd_sounds.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/pump_app.dart';

const _toggle = ValueKey<String>(ReadingHelpToggle.toggleKey);

Finder _line(String reading) => find.byKey(ValueKey<String>('${ReadingLine.keyPrefix}:$reading'));

/// A Japanese card: readings for its faces and for its question, as the API sends them.
TheoryCard _card({String cefr = 'A1', bool readings = true, Map<String, dynamic>? question}) => TheoryCard.fromJson({
      'id': 7,
      'name': 'syntax.particle.wa',
      'cefr': cefr,
      'content': {
        'title': 'wa marks the topic',
        'key': 'は',
        'rule': 'Put `は` after the topic.',
        'table': {
          'header': ['Form', 'Use'],
          'rows': [
            ['`は`', 'topic'],
            ['`が`', 'subject'],
          ],
        },
        'examples': [
          {'text': 'ねこは ちいさいです。', 'translation': 'The cat is small.'},
        ],
        if (readings) 'readings': {'ねこは ちいさいです。': 'Neko wa chiisai desu.', 'は': 'wa', 'が': 'ga'},
      },
      'question': question ??
          {
            'id': 1,
            'type': 'mcq',
            'kind': 'practice',
            'prompt': 'Which politely says the cat is small?',
            'explain': '`です` follows the adjective.',
            'payload': {
              'choices': [
                {'id': 'a', 'text': 'ねこは ちいさいです。'},
                {'id': 'b', 'text': 'ねこは ちいさいだです。'},
              ],
              'correct_id': 'a',
            },
            if (readings)
              'readings': {
                'ねこは ちいさいです。': 'Neko wa chiisai desu.',
                'ねこは ちいさいだです。': 'Neko wa chiisai da desu.',
                'です': 'desu',
              },
          },
    });

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ReadingHelpController.instance = ReadingHelpController();
    AnswerSounds.debugOnPlay = (_) {};
  });
  tearDown(() => AnswerSounds.debugOnPlay = null);

  Future<void> pump(WidgetTester tester, TheoryCard card, {bool quiz = true}) async {
    await pumpLocalizedApp(
      tester,
      Align(alignment: Alignment.topCenter, child: TheoryFlipCard(card: card, quiz: quiz)),
      size: const Size(390, 844),
    );
    await tester.pumpAndSettle();
  }

  test('the models read the readings; a card without any has none', () {
    final card = _card();
    expect(card.content.readings['は'], 'wa');
    expect(card.question!.readings['です'], 'desu');
    expect(_card(readings: false).content.readings, isEmpty);
    expect(_card(readings: false).question!.readings, isEmpty);
  });

  test('until the learner chooses, the help shows at A1 only; their choice holds at every level', () async {
    final help = ReadingHelpController.instance;
    expect(help.showsFor('A1'), isTrue);
    expect(help.showsFor('a1.2'), isTrue);
    expect(help.showsFor('A2'), isFalse);
    help.set(false);
    expect(help.showsFor('A1'), isFalse);
    help.set(true);
    expect(help.showsFor('B1'), isTrue);
    // Remembered on the device.
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final next = ReadingHelpController();
    await next.load();
    expect(next.choice, isTrue);
  });

  testWidgets('an A1 question shows each choice with its reading, and the switch hides them', (tester) async {
    await pump(tester, _card());
    expect(_line('Neko wa chiisai desu.'), findsOneWidget);
    expect(_line('Neko wa chiisai da desu.'), findsOneWidget);

    await tester.tap(find.byKey(_toggle).hitTestable());
    await tester.pumpAndSettle();
    expect(_line('Neko wa chiisai desu.'), findsNothing);
    expect(ReadingHelpController.instance.choice, isFalse);

    await tester.tap(find.byKey(_toggle).hitTestable());
    await tester.pumpAndSettle();
    expect(_line('Neko wa chiisai da desu.'), findsOneWidget);
  });

  testWidgets('from A2 on the readings stay hidden until the learner asks for them', (tester) async {
    await pump(tester, _card(cefr: 'A2'));
    expect(_line('Neko wa chiisai desu.'), findsNothing);
    await tester.tap(find.byKey(_toggle).hitTestable());
    await tester.pumpAndSettle();
    expect(_line('Neko wa chiisai desu.'), findsOneWidget);
  });

  testWidgets('the rule side reads its table cells and the forms in the rule', (tester) async {
    await pump(tester, _card(), quiz: false);
    // The table's は and が, each under its cell; the rule's は inside its badge.
    expect(_line('wa'), findsOneWidget);
    expect(_line('ga'), findsOneWidget);
    expect(find.textContaining('wa', findRichText: true), findsWidgets);
  });

  testWidgets('a fill-in question reads its sentence, and the answer once solved', (tester) async {
    final card = _card(question: {
      'id': 2,
      'type': 'close',
      'kind': 'practice',
      'prompt': 'Fill in the topic particle.',
      'explain': 'The topic takes `は`.',
      'payload': {'sentence': 'ねこ ___ ちいさいです。', 'correct': 'は'},
      'readings': {'ねこ ___ ちいさいです。': 'Neko ___ chiisai desu.', 'は': 'wa'},
    });
    await pump(tester, card);
    expect(_line('Neko ___ chiisai desu.'), findsOneWidget);
    await pumpLocalizedApp(
      tester,
      Align(alignment: Alignment.topCenter, child: TheoryFlipCard(card: card, quiz: true, answered: true)),
      size: const Size(390, 844),
    );
    await tester.pumpAndSettle();
    expect(_line('Neko wa chiisai desu.'), findsOneWidget);
  });

  Map<String, dynamic> closeQuestion() => {
        'id': 2,
        'type': 'close',
        'kind': 'practice',
        'prompt': 'Fill in the topic particle.',
        'explain': 'The topic takes `は`.',
        'payload': {'sentence': 'ねこ ___ ちいさいです。', 'correct': 'は'},
        'readings': {'ねこ ___ ちいさいです。': 'Neko ___ chiisai desu.', 'は': 'wa'},
      };
  const input = ValueKey<String>(TheoryQuestionView.closeInputKey);
  const submit = ValueKey<String>(TheoryQuestionView.closeSubmitKey);
  const hint = ValueKey<String>(TheoryQuestionView.closeHintKey);

  testWidgets('a fill-in answer typed in Latin letters shows in the reading and counts', (tester) async {
    TheoryResult? result;
    await pumpLocalizedApp(
      tester,
      Align(
        alignment: Alignment.topCenter,
        child: TheoryFlipCard(card: _card(question: closeQuestion()), quiz: true, onAnswered: (r) => result = r),
      ),
      size: const Size(390, 844),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(input), 'wa');
    await tester.pump();
    // What is typed stands in the reading's gap; the sentence's own gap stays open.
    expect(_line('Neko wa chiisai desu.'), findsOneWidget);
    await tester.tap(find.byKey(submit));
    await tester.pumpAndSettle();
    expect(result, TheoryResult.success);
    expect(_line('Neko wa chiisai desu.'), findsOneWidget);
    expect(find.text('は'), findsWidgets);
  });

  testWidgets('the script still counts, and the hint spells the reading for Latin typing', (tester) async {
    TheoryResult? result;
    await pumpLocalizedApp(
      tester,
      Align(
        alignment: Alignment.topCenter,
        child: TheoryFlipCard(card: _card(question: closeQuestion()), quiz: true, onAnswered: (r) => result = r),
      ),
      size: const Size(390, 844),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(hint));
    await tester.pump();
    expect(_line('Neko w chiisai desu.'), findsOneWidget);
    await tester.enterText(find.byKey(input), 'は');
    await tester.pump();
    expect(_line('Neko ___ chiisai desu.'), findsOneWidget);
    await tester.tap(find.byKey(submit));
    await tester.pumpAndSettle();
    expect(result, TheoryResult.hint);
  });

  testWidgets('with the help off, Latin letters are a wrong answer', (tester) async {
    ReadingHelpController.instance.set(false);
    TheoryResult? result;
    await pumpLocalizedApp(
      tester,
      Align(
        alignment: Alignment.topCenter,
        child: TheoryFlipCard(card: _card(question: closeQuestion()), quiz: true, onAnswered: (r) => result = r),
      ),
      size: const Size(390, 844),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(input), 'wa');
    await tester.pump();
    await tester.tap(find.byKey(submit));
    await tester.pumpAndSettle();
    expect(result, isNull);
  });

  testWidgets('a card without readings has no switch and no reading', (tester) async {
    await pump(tester, _card(readings: false));
    expect(find.byKey(_toggle), findsNothing);
    expect(find.byType(ReadingLine), findsNothing);
  });
}
