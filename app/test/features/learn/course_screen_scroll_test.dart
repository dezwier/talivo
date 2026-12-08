import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/features/learn/presentation/screens/course_screen.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import 'package:archipelago/src/features/shared/providers/cefr_progress_provider.dart';
import 'package:archipelago/src/features/shared/providers/connectivity_provider.dart';
import '../../support/pump_app.dart';

void main() {
  testWidgets('scrollToTop returns the course path list to the start',
      (tester) async {
    final key = GlobalKey<CourseScreenState>();
    final auth = AuthProvider();
    final connectivity = ConnectivityProvider();
    final cefrProgress = CefrProgressProvider(auth);
    addTearDown(auth.dispose);
    addTearDown(connectivity.dispose);
    addTearDown(cefrProgress.dispose);

    await pumpLocalizedApp(
      tester,
      CourseScreen(key: key),
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<ConnectivityProvider>.value(
          value: connectivity,
        ),
        ChangeNotifierProvider<CefrProgressProvider>.value(
          value: cefrProgress,
        )
      ],
    );
    await tester.pumpAndSettle();

    final listFinder = find.byKey(const ValueKey<String>('course-path-list'));
    expect(listFinder, findsOneWidget);
    final controller = tester.widget<ListView>(listFinder).controller!;
    await tester.drag(listFinder, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(0));

    key.currentState!.scrollToTop();
    await tester.pumpAndSettle();
    expect(controller.offset, 0);
  });
}
