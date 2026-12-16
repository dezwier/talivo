import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/course/presentation/widgets/board/course_loading_placeholder.dart';
import '../../../support/pump_app.dart';

void main() {
  testWidgets('course loading shows a pulsing path without a spinner',
      (tester) async {
    await pumpLocalizedApp(
      tester,
      ListView(
        children: const [
          CourseLoadingPlaceholder(),
        ],
      ),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey(CourseLoadingPlaceholder.keyName)),
      findsOneWidget,
    );
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('course loading includes hub card bones not live shortcuts',
      (tester) async {
    await pumpLocalizedApp(
      tester,
      ListView(
        children: const [
          CourseLoadingPlaceholder(),
        ],
      ),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey(CourseLoadingPlaceholder.keyName)),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('course-open-catalog')), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
