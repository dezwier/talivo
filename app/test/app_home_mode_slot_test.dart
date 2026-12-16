import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/app_home_mode_slot.dart';
import 'package:archipelago/src/features/shared/domain/study_mode.dart';

import 'support/pump_app.dart';

class _Counter extends StatefulWidget {
  const _Counter(this.label);

  final String label;

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int taps = 0;

  @override
  Widget build(BuildContext context) =>
      TextButton(onPressed: () => setState(() => taps++), child: Text('${widget.label} $taps'));
}

void main() {
  Widget slot(StudyMode mode, {required List<StudyMode> built}) => localizedApp(StudyModeTabSlot(
        mode: mode,
        vocabulary: (context) {
          built.add(StudyMode.vocabulary);
          return const _Counter('learn');
        },
        theory: (context) {
          built.add(StudyMode.theory);
          return const _Counter('course');
        },
      ));

  testWidgets('switching the mode swaps the screen (Learn and the Course, Cards and theory cards)', (tester) async {
    final built = <StudyMode>[];
    await tester.pumpWidget(slot(StudyMode.vocabulary, built: built));
    expect(find.text('learn 0'), findsOneWidget);
    expect(find.text('course 0'), findsNothing);
    expect(built, isNot(contains(StudyMode.theory)), reason: 'the theory screen waits until it is first shown');

    await tester.tap(find.text('learn 0'));
    await tester.pump();

    await tester.pumpWidget(slot(StudyMode.theory, built: built));
    expect(find.text('course 0'), findsOneWidget);
    expect(find.text('learn 1'), findsNothing);

    // Back: the vocabulary screen kept its state.
    await tester.pumpWidget(slot(StudyMode.vocabulary, built: built));
    expect(find.text('learn 1'), findsOneWidget);
    expect(find.text('course 0'), findsNothing);
  });

  testWidgets('a theory first start builds no vocabulary screen until it is shown', (tester) async {
    final built = <StudyMode>[];
    await tester.pumpWidget(slot(StudyMode.theory, built: built));
    expect(find.text('course 0'), findsOneWidget);
    expect(built, isNot(contains(StudyMode.vocabulary)));
  });
}
