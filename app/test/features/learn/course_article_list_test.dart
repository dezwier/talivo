import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/course/course_list_overlay.dart';
import '../../support/pump_app.dart';
import '../../support/grammar_fixtures.dart';

void main() {
  testWidgets('lockUpcoming greys later articles and blocks opening them',
      (tester) async {
    final opened = <int>[];
    await pumpLocalizedApp(
      tester,
      CourseArticleList(
        lockUpcoming: true,
        showReadCheck: true,
        features: [
          itemFeature(id: 1, title: 'Past article', read: true),
          itemFeature(id: 2, title: 'Current article'),
          itemFeature(id: 3, title: 'Later article'),
        ],
        onSelect: (feature) => opened.add(feature.id),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.lock_rounded), findsOneWidget);
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);

    await tester.tap(find.textContaining('Current article').first);
    await tester.pumpAndSettle();
    expect(opened, [2]);
  });

  testWidgets('completed lists stay unlocked when lockUpcoming is on',
      (tester) async {
    await pumpLocalizedApp(
      tester,
      CourseArticleList(
        lockUpcoming: true,
        showReadCheck: true,
        features: [
          itemFeature(id: 1, title: 'Done one', read: true),
          itemFeature(id: 2, title: 'Done two', read: true),
        ],
        onSelect: (_) {},
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.lock_rounded), findsNothing);
    expect(find.byIcon(Icons.check_circle_rounded), findsNWidgets(2));
  });
}
