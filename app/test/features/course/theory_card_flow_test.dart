import 'dart:async';

import 'package:archipelago/src/constants/api_config.dart';
import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/course/data/course_service.dart';
import 'package:archipelago/src/features/course/domain/theory_answer.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_card_controller.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/question_choice_bodies.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_flow.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_view.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_question_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lfd_sounds/lfd_sounds.dart';

import '../../support/pump_app.dart';
import 'theory_card_fixtures.dart';

class _Pending implements CourseTransport {
  final reply = Completer<dynamic>();

  @override
  Future<dynamic> get(String path, {Map<String, String>? queryParameters}) => reply.future;

  @override
  Future<dynamic> post(String path, {Object? body}) async => null;
}

ValueKey<String> _key(String name) => ValueKey<String>(name);

void main() {
  // The recorder stands in for the lesson outbox here: course_card_controller_test covers the
  // PendingLesson and the outbox (its statics do not survive fake-async widget tests).
  late List<(TheoryAnswer, String)> sent;
  late List<bool> played;

  Map<String, dynamic> item() => sent.single.$1.toJson();
  String kind() => sent.single.$2;

  CourseCardController recording({CourseService service = const CourseService()}) =>
      CourseCardController(recorder: (answer, kind) async => sent.add((answer, kind)), service: service);

  setUp(() {
    sent = [];
    played = [];
    AnswerSounds.debugOnPlay = played.add;
  });
  tearDown(() => AnswerSounds.debugOnPlay = null);

  Future<CourseCardController> pumpCard(WidgetTester tester, TheoryCard card) async {
    final controller = recording()..show(card);
    addTearDown(controller.dispose);
    await pumpLocalizedApp(tester, TheoryCardFlow(controller: controller), size: const Size(500, 2400));
    await tester.pumpAndSettle();
    return controller;
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(_key(key)));
    await tester.tap(find.byKey(_key(key)));
    await tester.pumpAndSettle();
  }

  testWidgets('a new card: front, then Add records a discovery and the question is practice', (tester) async {
    await pumpCard(tester, ruleFirstCard());

    expect(find.text('lo before z'), findsOneWidget);
    expect(find.byKey(_key(TheoryCardFront.examplesKey)), findsOneWidget);
    expect(find.text('Which article goes before zaino?'), findsNothing);

    await tapKey(tester, TheoryCardFlow.addKey);
    expect(kind(), 'new');
    expect(item()['exercise_type'], 'theory_discovery');
    expect(find.byKey(_key(TheoryCardFlow.addKey)), findsNothing);
    expect(find.text('Which article goes before zaino?'), findsOneWidget);

    await tapKey(tester, TheoryQuestionView.choiceKey('a'));
    await tapKey(tester, TheoryQuestionView.choiceKey('b'));
    expect(played, [false, true]);
    expect(sent, hasLength(1), reason: 'practice is not recorded');
    expect(find.text('zaino starts with z, which takes lo.'), findsOneWidget);
    expect(find.text('lo before z'), findsOneWidget);
  });

  testWidgets('a new card: practice can be skipped', (tester) async {
    await pumpCard(tester, ruleFirstCard());
    await tapKey(tester, TheoryCardFlow.addKey);
    await tapKey(tester, TheoryCardFlow.skipKey);
    expect(find.text('Which article goes before zaino?'), findsNothing);
    expect(find.text('lo before z'), findsOneWidget);
    expect(sent, hasLength(1));
  });

  testWidgets('a card in the deck: question first; a wrong try records fail, then explain and the front',
      (tester) async {
    await pumpCard(tester, questionFirstCard());

    expect(find.text('Which article goes before zaino?'), findsOneWidget);
    expect(find.text('il, lo or l before a noun'), findsNothing);
    expect(find.byKey(_key(TheoryCardFlow.addKey)), findsNothing);

    await tapKey(tester, TheoryQuestionView.choiceKey('c'));
    expect(sent, isEmpty, reason: 'recorded once the question is done');
    await tapKey(tester, TheoryQuestionView.choiceKey('b'));

    expect(kind(), 'learned');
    expect(item()['exercise_type'], 'theory_question');
    expect(item()['theory_question_id'], 31);
    expect(item()['result'], 'fail');
    expect(find.text('zaino starts with z, which takes lo.'), findsOneWidget);
    expect(find.text('il, lo or l before a noun'), findsOneWidget);
  });

  testWidgets('right at once records success', (tester) async {
    await pumpCard(tester, questionFirstCard());
    await tapKey(tester, TheoryQuestionView.choiceKey('b'));
    expect(item()['result'], 'success');
  });

  testWidgets('a close question answered with hints records hint', (tester) async {
    await pumpCard(tester, TheoryCard.fromJson(questionFirstJson(questionJson: closeQuestionJson())));
    await tapKey(tester, TheoryQuestionView.closeHintKey); // L
    await tapKey(tester, TheoryQuestionView.closeHintKey); // Lo
    await tapKey(tester, TheoryQuestionView.closeSubmitKey);
    expect(item()['result'], 'hint');
    expect(played, [true]);
  });

  testWidgets('revealing a close answer records fail and plays nothing', (tester) async {
    await pumpCard(tester, TheoryCard.fromJson(questionFirstJson(questionJson: closeQuestionJson())));
    await tapKey(tester, TheoryQuestionView.closeRevealKey);
    expect(item()['result'], 'fail');
    expect(played, isEmpty);
    expect(find.text('s + consonant takes lo.'), findsOneWidget);
  });

  testWidgets('a match question: a wrong pair, then all matched, records fail', (tester) async {
    await pumpCard(
      tester,
      TheoryCard.fromJson(questionFirstJson(questionJson: {
        'id': 33,
        'type': 'match',
        'kind': 'theory',
        'prompt': 'Match the article.',
        'explain': 'z takes lo.',
        'payload': {
          'pairs': [
            {'left': 'il', 'right': 'libro'},
            {'left': 'lo', 'right': 'zaino'},
          ],
        },
      })),
    );
    await tapKey(tester, QuestionMatchBody.leftKey('il'));
    await tapKey(tester, QuestionMatchBody.rightKey('zaino'));
    expect(played, [false]);
    expect(sent, isEmpty);
    await tapKey(tester, QuestionMatchBody.leftKey('il'));
    await tapKey(tester, QuestionMatchBody.rightKey('libro'));
    await tapKey(tester, QuestionMatchBody.leftKey('lo'));
    await tapKey(tester, QuestionMatchBody.rightKey('zaino'));
    expect(item()['result'], 'fail');
    expect(find.text('z takes lo.'), findsOneWidget);
  });

  testWidgets('an order question: the words in order record success', (tester) async {
    await pumpCard(
      tester,
      TheoryCard.fromJson(questionFirstJson(questionJson: {
        'id': 34,
        'type': 'order',
        'kind': 'practice',
        'prompt': 'Put the words in order.',
        'explain': 'Article, noun, verb.',
        'payload': {
          'tokens': ['zaino', 'Lo', 'pesa'],
          'correct': ['Lo', 'zaino', 'pesa'],
        },
      })),
    );
    for (final word in ['Lo', 'zaino', 'pesa']) {
      await tester.tap(find.text(word));
      await tester.pumpAndSettle();
    }
    expect(item()['result'], 'success');
    expect(played, [true]);
  });

  testWidgets('a card without an image has no image area', (tester) async {
    await pumpCard(tester, ruleFirstCard());
    expect(find.byKey(_key(TheoryCardFront.imageKey)), findsNothing);
  });

  testWidgets('a card with an image keeps its area while it loads', (tester) async {
    final controller = recording()..show(TheoryCard.fromJson(ruleFirstJson(imageUrl: 'https://media.example/x.png')));
    addTearDown(controller.dispose);
    await pumpLocalizedApp(tester, TheoryCardFlow(controller: controller), size: const Size(500, 2400));
    await tester.pump(const Duration(milliseconds: 100));
    final area = tester.getSize(find.byKey(_key(TheoryCardFront.imageKey)));
    expect(area.height, greaterThan(100));
  });

  for (final (raw, expected) in [
    ('/assets/theory/x.png', '${ApiConfig.baseUrl}/assets/theory/x.png'),
    ('assets/theory/x.png', '${ApiConfig.baseUrl}/assets/theory/x.png'),
    ('https://media.example/x.png', 'https://media.example/x.png'),
  ]) {
    testWidgets('the image $raw loads from $expected', (tester) async {
      final controller = recording()..show(TheoryCard.fromJson(ruleFirstJson(imageUrl: raw)));
      addTearDown(controller.dispose);
      await pumpLocalizedApp(tester, TheoryCardFlow(controller: controller), size: const Size(500, 2400));
      await tester.pump(const Duration(milliseconds: 100));
      final image = tester.widget<Image>(
        find.descendant(of: find.byKey(_key(TheoryCardFront.imageKey)), matching: find.byType(Image)),
      );
      expect((image.image as NetworkImage).url, expected);
    });
  }

  testWidgets('a card with a table shows its header and cells, no examples', (tester) async {
    await pumpCard(
      tester,
      TheoryCard.fromJson(ruleFirstJson(
        examples: const [],
        table: {
          'header': ['Article', 'Before'],
          'rows': [
            ['il', 'consonant'],
            ['lo', 'z'],
          ],
        },
      )),
    );
    expect(find.byKey(_key(TheoryCardFront.tableKey)), findsOneWidget);
    expect(find.text('Article'), findsOneWidget);
    expect(find.text('consonant'), findsOneWidget);
    expect(find.byKey(_key(TheoryCardFront.examplesKey)), findsNothing);
  });

  testWidgets('a card with examples shows each with its translation', (tester) async {
    await pumpCard(tester, ruleFirstCard());
    expect(find.text('Lo zaino è pesante.'), findsOneWidget);
    expect(find.text('The backpack is heavy.'), findsOneWidget);
    expect(find.byKey(_key(TheoryCardFront.tableKey)), findsNothing);
  });

  testWidgets('backticked words in an example show without backticks', (tester) async {
    await pumpCard(
      tester,
      TheoryCard.fromJson(ruleFirstJson(examples: const [
        {'text': '`Lo` zaino è pesante.', 'translation': 'The backpack is heavy.'},
      ])),
    );
    expect(findRichText('`'), findsNothing);
    expect(find.text('Lo'), findsOneWidget);
  });

  testWidgets('a table shows at most 3 columns and 3 rows, as the server allows', (tester) async {
    await pumpCard(
      tester,
      TheoryCard.fromJson(ruleFirstJson(
        examples: const [],
        table: {
          'header': ['h1', 'h2', 'h3', 'h4'],
          'rows': [
            ['a1', 'a2', 'a3', 'a4'],
            ['b1', 'b2', 'b3', 'b4'],
            ['c1', 'c2', 'c3', 'c4'],
            ['d1', 'd2', 'd3', 'd4'],
          ],
        },
      )),
    );
    expect(find.text('h3'), findsOneWidget);
    expect(find.text('c3'), findsOneWidget);
    expect(find.text('h4'), findsNothing);
    expect(find.text('a4'), findsNothing);
    expect(find.text('d1'), findsNothing);
  });

  testWidgets('signed out, a new card shows its front without Add or "In your cards"', (tester) async {
    final controller = CourseCardController.recordingLessons(userId: null, nativeLanguage: null)..show(ruleFirstCard());
    addTearDown(controller.dispose);
    await pumpLocalizedApp(tester, TheoryCardFlow(controller: controller), size: const Size(500, 2400));
    await tester.pumpAndSettle();
    expect(find.text('lo before z'), findsOneWidget);
    expect(find.byKey(_key(TheoryCardFlow.addKey)), findsNothing);
    expect(find.byKey(_key(TheoryCardFlow.addedKey)), findsNothing);
  });

  testWidgets('a new card without a question: the front and Add, nothing after', (tester) async {
    await pumpCard(tester, ruleFirstCard(question: false));
    await tapKey(tester, TheoryCardFlow.addKey);
    expect(kind(), 'new');
    expect(find.text('lo before z'), findsOneWidget);
    expect(find.byKey(_key(TheoryCardFlow.addKey)), findsNothing);
    expect(find.byType(TheoryQuestionView), findsNothing);
  });

  testWidgets('a card in the deck without a question: the front only', (tester) async {
    await pumpCard(tester, questionFirstCard(question: false));
    expect(find.text('il, lo or l before a noun'), findsOneWidget);
    expect(find.byKey(_key(TheoryCardFlow.addKey)), findsNothing);
    expect(find.byType(TheoryQuestionView), findsNothing);
  });

  testWidgets('a card that is not there says it is coming soon', (tester) async {
    final transport = _Pending();
    final controller = recording(service: CourseService(transport: transport));
    addTearDown(controller.dispose);
    unawaited(controller.open(5));
    await pumpLocalizedApp(tester, TheoryCardFlow(controller: controller));
    await tester.pump();
    expect(find.byKey(_key(TheoryCardFlow.loadingKey)), findsOneWidget);
    transport.reply.completeError(NotFoundException('gone'));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(_key(TheoryCardFlow.unavailableKey)), findsOneWidget);
  });
}
