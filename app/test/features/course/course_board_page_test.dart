import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_controller.dart';
import 'package:archipelago/src/features/course/presentation/screens/course_board_page.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_step.dart';

import '../../support/pump_app.dart';
import 'course_fakes.dart';

/// [categories] learn stops of three cards at A1, the first [done] of them (and their practice)
/// done; one A2 stop after.
List<int> _ids(int c) => [for (var i = 0; i < 3; i++) c * 3 + i + 1];

Future<CourseController> _controller(int categories, int done) async {
  final service = FakeCourseService(boards: {
    'en-it': courseBoard([
      for (var c = 0; c < categories; c++)
        for (final id in _ids(c))
          courseStep(id, category: 'cat$c', inDeck: c < done, bin: c < done ? 1 : 0, practiced: c < done),
      for (final id in [900, 901, 902]) courseStep(id, cefr: 'A2', category: 'later'),
    ]),
  });
  final controller = CourseController(service: service);
  await controller.setPair(nativeLanguage: 'en', learningLanguage: 'it');
  return controller;
}

class _Calls {
  final opened = <CourseStop>[];
  var continued = 0;
}

Future<_Calls> _pumpHost(WidgetTester tester, CourseController controller) async {
  final calls = _Calls();
  await pumpLocalizedApp(
    tester,
    Builder(
      builder: (context) => Center(
        child: TextButton(
          onPressed: () => showCourseBoardPage(
            context,
            controller: controller,
            onOpenStop: (stop, closeThen) => calls.opened.add(stop),
            onContinue: () => calls.continued++,
          ),
          child: const Text('open board'),
        ),
      ),
    ),
    size: const Size(390, 844),
  );
  await tester.tap(find.text('open board'));
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  testWidgets('opens on the current stop, scrolled to it, under "Course path"', (tester) async {
    final controller = await _controller(12, 9);
    addTearDown(controller.dispose);
    controller.selectLevel('A2');
    await _pumpHost(tester, controller);

    expect(find.byKey(const ValueKey(CourseBoardPage.pageKey)), findsOneWidget);
    expect(find.text('Course path'), findsOneWidget);
    expect(controller.selectedCefr, 'A1');
    final here = controller.currentStop!.key;
    final rect = tester.getRect(find.byKey(ValueKey(CourseGooseStep.stepKey(here))));
    expect(rect.top, greaterThan(0));
    expect(rect.bottom, lessThan(844));
  });

  testWidgets('back closes the page', (tester) async {
    final controller = await _controller(3, 0);
    addTearDown(controller.dispose);
    await _pumpHost(tester, controller);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey(CourseBoardPage.pageKey)), findsNothing);
  });

  testWidgets('the Next chip closes the page, then starts', (tester) async {
    final controller = await _controller(3, 0);
    addTearDown(controller.dispose);
    final calls = await _pumpHost(tester, controller);
    await tester.tap(find.byKey(const ValueKey(CourseGooseStep.continueKey)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey(CourseBoardPage.pageKey)), findsNothing);
    expect(calls.continued, 1);
  });

  testWidgets('a stop opens through the tab, which may close the page first', (tester) async {
    final controller = await _controller(3, 0);
    addTearDown(controller.dispose);
    final calls = await _pumpHost(tester, controller);
    await tester.tap(find.byKey(ValueKey(CourseGooseStep.stepKey(controller.currentStop!.key))));
    await tester.pumpAndSettle();
    expect(calls.opened.single.key, controller.currentStop!.key);
    expect(find.byKey(const ValueKey(CourseBoardPage.pageKey)), findsOneWidget, reason: 'opening alone keeps it');
  });

  testWidgets('the board going away (signed out, another pair) closes the page', (tester) async {
    final controller = await _controller(3, 0);
    addTearDown(controller.dispose);
    await _pumpHost(tester, controller);
    controller.forgetUnless(42);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey(CourseBoardPage.pageKey)), findsNothing);
  });
}
