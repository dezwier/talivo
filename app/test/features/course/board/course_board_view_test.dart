import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/course/domain/course_path.dart';
import 'package:archipelago/src/features/course/presentation/controllers/course_controller.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_board_view.dart';
import 'package:archipelago/src/features/course/presentation/widgets/board/course_goose_step.dart';

import '../../../support/pump_app.dart';
import '../course_fakes.dart';

/// [categories] learn stops of three cards at A1, the first [done] of them (and their practice)
/// done; one A2 stop after.
List<int> _ids(int c) => [for (var i = 0; i < 3; i++) c * 3 + i + 1];

Future<CourseController> _controller(int categories, int done) async {
  final service = FakeCourseService(boards: {
    'en-it': courseBoard([
      for (var c = 0; c < categories; c++)
        for (final id in _ids(c))
          courseStep(id, category: 'cat$c', inDeck: c < done, bin: c < done ? 1 : 0),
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

Future<_Calls> _pump(WidgetTester tester, CourseController controller) async {
  final calls = _Calls();
  await pumpLocalizedApp(
    tester,
    CourseBoardView(
      controller: controller,
      onOpenStop: calls.opened.add,
      onContinue: () => calls.continued++,
    ),
    size: const Size(390, 844),
  );
  await tester.pumpAndSettle();
  return calls;
}

void main() {
  testWidgets('scrolled to the current stop on the level selected', (tester) async {
    final controller = await _controller(12, 9);
    addTearDown(controller.dispose);
    controller.showCurrentLevel();
    await _pump(tester, controller);

    expect(controller.selectedCefr, 'A1');
    final here = controller.currentStop!.key;
    final rect = tester.getRect(find.byKey(ValueKey(CourseGooseStep.stepKey(here))));
    expect(rect.top, greaterThan(0));
    expect(rect.bottom, lessThan(844));
    final list = tester.widget<ListView>(find.byKey(const ValueKey(CourseBoardView.listKey)));
    expect(list.controller!.offset, greaterThan(0), reason: 'the stop is far down the level');
  });

  testWidgets('the Next chip and a stop go to the tab', (tester) async {
    final controller = await _controller(3, 0);
    addTearDown(controller.dispose);
    final calls = await _pump(tester, controller);
    await tester.tap(find.byKey(const ValueKey(CourseGooseStep.continueKey)));
    await tester.pumpAndSettle();
    expect(calls.continued, 1);
    await tester.tap(find.byKey(ValueKey(CourseGooseStep.stepKey(controller.currentStop!.key))));
    await tester.pumpAndSettle();
    expect(calls.opened.single.key, controller.currentStop!.key);
  });

  testWidgets('under Apple\'s floating tab bar the board scrolls on until its end clears the bar', (tester) async {
    final controller = await _controller(12, 9);
    addTearDown(controller.dispose);
    Future<double> maxScroll(double bar) async {
      await pumpLocalizedApp(
        tester,
        Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(padding: EdgeInsets.only(bottom: bar)),
            child: CourseBoardView(controller: controller, onOpenStop: (_) {}),
          ),
        ),
        size: const Size(390, 844),
      );
      await tester.pumpAndSettle();
      return tester
          .state<ScrollableState>(find
              .descendant(of: find.byKey(const ValueKey(CourseBoardView.listKey)), matching: find.byType(Scrollable))
              .first)
          .position
          .maxScrollExtent;
    }

    final without = await maxScroll(0);
    expect(await maxScroll(90), without + 90);
  });
}

