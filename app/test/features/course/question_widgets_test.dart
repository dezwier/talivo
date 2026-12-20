import 'package:archipelago/src/features/course/domain/theory_question_payload.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/question_header.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/question_motion.dart';
import 'package:archipelago/src/features/course/presentation/widgets/question/question_tile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/pump_app.dart';
import 'theory_card_fixtures.dart';

ValueKey<String> _key(String name) => ValueKey<String>(name);

McqPayload _mcq() => McqPayload.fromJson(mcqQuestionJson()['payload'] as Map<String, dynamic>);

/// Feedback whose ticks a test bumps.
class _Ticks extends StatefulWidget {
  const _Ticks();

  @override
  State<_Ticks> createState() => _TicksState();
}

class _TicksState extends State<_Ticks> {
  int pop = 0;
  int shake = 0;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          QuestionFeedback(popTick: pop, shakeTick: shake, burst: true, child: const Text('tile')),
          TextButton(onPressed: () => setState(() => shake++), child: const Text('shake')),
          TextButton(onPressed: () => setState(() => pop++), child: const Text('pop')),
        ],
      );
}

void main() {
  testWidgets('the kind label names a multiple-choice question', (tester) async {
    await pumpLocalizedApp(tester, QuestionKindLabel(payload: _mcq()));
    expect(find.byKey(_key(QuestionKindLabel.labelKey)), findsOneWidget);
    expect(find.text('PICK ONE'), findsOneWidget);
  });

  testWidgets('the streak shows from 2 on', (tester) async {
    await pumpLocalizedApp(tester, const QuestionStreakBadge(streak: 3));
    expect(find.text('🔥 3 in a row'), findsOneWidget);

    await pumpLocalizedApp(tester, const QuestionStreakBadge(streak: 1));
    expect(find.byKey(_key(QuestionStreakBadge.badgeKey)), findsNothing);
  });

  testWidgets('the header has no streak outside a lesson and keeps its height', (tester) async {
    await pumpLocalizedApp(tester, QuestionHeader(payload: _mcq()));
    expect(find.byKey(_key(QuestionStreakBadge.badgeKey)), findsNothing);
    final without = tester.getSize(find.byType(QuestionHeader)).height;

    await pumpLocalizedApp(tester, QuestionHeader(payload: _mcq(), streak: 4));
    expect(find.byKey(_key(QuestionStreakBadge.badgeKey)), findsOneWidget);
    expect(tester.getSize(find.byType(QuestionHeader)).height, without);
  });

  testWidgets('a tile takes the tap on its tap key and is as tall pressed', (tester) async {
    var taps = 0;
    await pumpLocalizedApp(
      tester,
      QuestionTile(
        tapKey: _key('tile'),
        fill: Colors.grey,
        badge: 'A',
        onTap: () => taps++,
        child: const Text('lo'),
      ),
    );
    final height = tester.getSize(find.byType(QuestionTile)).height;
    final gesture = await tester.startGesture(tester.getCenter(find.byKey(_key('tile'))));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(QuestionTile)).height, height);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(find.text('A'), findsOneWidget);
  });

  testWidgets('pop and shake settle', (tester) async {
    await pumpLocalizedApp(tester, const _Ticks());
    final rest = tester.getRect(find.text('tile'));
    await tester.tap(find.text('shake'));
    await tester.pump(); // the frame that starts the shake
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.getRect(find.text('tile')), isNot(rest), reason: 'it moves while shaking');
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('tile')), rest);
    await tester.tap(find.text('pop'));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.text('tile')), rest);
  });

  testWidgets('with reduced motion nothing moves', (tester) async {
    await pumpLocalizedApp(
      tester,
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: const _Ticks(),
        ),
      ),
    );
    final rest = tester.getRect(find.text('tile'));
    await tester.tap(find.text('shake'));
    await tester.pump(); // the frame that starts the shake
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.getRect(find.text('tile')), rest);
  });
}
