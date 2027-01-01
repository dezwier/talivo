import 'dart:async';

import 'package:archipelago/src/core/api/api_exceptions.dart';
import 'package:archipelago/src/features/course/domain/theory_card.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_card_preview.dart';
import 'package:archipelago/src/features/course/presentation/widgets/theory_flip_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/pump_app.dart';
import 'course_fakes.dart';
import 'theory_card_fixtures.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    mockAudioPlayerChannels();
  });

  TheoryCard card(String title, {String? prompt}) => TheoryCard.fromJson({
        ...ruleFirstJson(title: title),
        'question': {...mcqQuestionJson(), if (prompt != null) 'prompt': prompt},
      });

  final loading = find.byKey(const ValueKey<String>(TheoryCardPreview.loadingKey));
  final failed = find.byKey(const ValueKey<String>(TheoryCardPreview.failedKey));
  TheoryCard shown(WidgetTester tester) => tester.widget<TheoryFlipCard>(find.byType(TheoryFlipCard)).card;

  /// The preview of card 11, whose request waits until the returned completer completes.
  Future<Completer<void>> open(WidgetTester tester, FakeCourseService service, {TheoryCard? kept, bool test = false}) async {
    final held = service.heldCard = Completer<void>();
    await pumpLocalizedApp(
      tester,
      TheoryCardPreview(step: courseStep(11), service: service, test: test, keptCard: (_) async => kept),
    );
    await tester.pump();
    await tester.pump();
    expect(service.cardCalls, [11]);
    return held;
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 1)); // the card's audio stop
    }
  }

  testWidgets("a kept card shows before the request answers; the API's card replaces it", (tester) async {
    final held = await open(tester, FakeCourseService(cards: {11: card('new')}), kept: card('kept'));
    expect(shown(tester).content.title, 'kept');
    expect(loading, findsNothing);
    held.complete();
    await tester.pumpAndSettle();
    expect(shown(tester).content.title, 'new');
    await close(tester);
  });

  testWidgets('a card that is being tested keeps its question', (tester) async {
    final held = await open(tester, FakeCourseService(cards: {11: card('new', prompt: 'Another?')}),
        kept: card('kept', prompt: 'This one?'), test: true);
    expect(shown(tester).question!.prompt, 'This one?');
    held.complete();
    await tester.pumpAndSettle();
    expect(shown(tester).question!.prompt, 'This one?');
    await close(tester);
  });

  testWidgets("a card that is being tested, kept without a question: the API's card with one replaces it",
      (tester) async {
    final held = await open(tester, FakeCourseService(cards: {11: card('new', prompt: 'This one?')}),
        kept: ruleFirstCard(title: 'kept', question: false), test: true);
    expect(shown(tester).question, isNull);
    held.complete();
    await tester.pumpAndSettle();
    expect(shown(tester).question!.prompt, 'This one?');
    await close(tester);
  });

  testWidgets('the request fails, or the API no longer has the card: the kept card stays', (tester) async {
    for (final service in [FakeCourseService()..cardError = NetworkException('offline'), FakeCourseService()]) {
      final held = await open(tester, service, kept: card('kept'));
      held.complete();
      await tester.pumpAndSettle();
      expect(shown(tester).content.title, 'kept');
      await close(tester);
    }
  });

  testWidgets('not kept: the placeholder, then the card, or that it did not load', (tester) async {
    final service = FakeCourseService(cards: {11: card('new')});
    var held = await open(tester, service);
    expect(loading, findsOneWidget);
    held.complete();
    await tester.pumpAndSettle();
    expect(shown(tester).content.title, 'new');
    await close(tester);

    held = await open(tester, FakeCourseService()..cardError = NetworkException('offline'));
    held.complete();
    await tester.pumpAndSettle();
    expect(failed, findsOneWidget);
  });
}
