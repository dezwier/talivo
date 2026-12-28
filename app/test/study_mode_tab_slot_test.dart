import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/study_mode_tab_slot.dart';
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
  Widget slot(StudyMode mode, {required List<StudyMode> built, bool ready = true}) => localizedApp(StudyModeTabSlot(
        mode: mode,
        ready: ready,
        symbols: (context) {
          built.add(StudyMode.symbols);
          return const _Counter('symbols');
        },
        vocabulary: (context) {
          built.add(StudyMode.vocabulary);
          return const _Counter('learn');
        },
        phrases: (context) {
          built.add(StudyMode.phrases);
          return const _Counter('phrases');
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

  testWidgets('the Phrases screen is built only when first shown, and then kept', (tester) async {
    final built = <StudyMode>[];
    await tester.pumpWidget(slot(StudyMode.vocabulary, built: built));
    expect(built, isNot(contains(StudyMode.phrases)));

    await tester.pumpWidget(slot(StudyMode.phrases, built: built));
    expect(find.text('phrases 0'), findsOneWidget);
    expect(find.text('learn 0'), findsNothing);
    await tester.tap(find.text('phrases 0'));
    await tester.pump();

    await tester.pumpWidget(slot(StudyMode.vocabulary, built: built));
    await tester.pumpWidget(slot(StudyMode.phrases, built: built));
    expect(find.text('phrases 1'), findsOneWidget);
  });

  testWidgets('a theory first start builds no vocabulary screen until it is shown', (tester) async {
    final built = <StudyMode>[];
    await tester.pumpWidget(slot(StudyMode.theory, built: built));
    expect(find.text('course 0'), findsOneWidget);
    expect(built, isNot(contains(StudyMode.vocabulary)));
  });

  testWidgets('until the mode is known (ready): a placeholder, and neither screen is built', (tester) async {
    final built = <StudyMode>[];
    await tester.pumpWidget(slot(StudyMode.vocabulary, built: built, ready: false));
    expect(find.byKey(const ValueKey<String>(StudyModeTabSlot.placeholderKey)), findsOneWidget);
    expect(built, isEmpty, reason: "a Theory user's Learn never starts loading");

    // The remembered Theory is in: only the theory screen is built.
    await tester.pumpWidget(slot(StudyMode.theory, built: built));
    expect(find.text('course 0'), findsOneWidget);
    expect(built, [StudyMode.theory]);
    expect(find.byKey(const ValueKey<String>(StudyModeTabSlot.placeholderKey)), findsNothing);

    // Another language: the placeholder again over the kept screens, then that pair's mode.
    await tester.pumpWidget(slot(StudyMode.vocabulary, built: built, ready: false));
    expect(find.byKey(const ValueKey<String>(StudyModeTabSlot.placeholderKey)), findsOneWidget);
    expect(find.text('course 0'), findsNothing);
    expect(built, isNot(contains(StudyMode.vocabulary)));
  });
}
