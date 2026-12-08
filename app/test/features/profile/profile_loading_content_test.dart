import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/profile/presentation/widgets/exercise_calendar_card.dart';
import 'package:archipelago/src/features/profile/presentation/widgets/profile_loading_content.dart';
import '../../support/pump_app.dart';

void main() {
  testWidgets('profile loading pulses bones without a live calendar',
      (tester) async {
    await pumpLocalizedApp(
      tester,
      const ProfileLoadingContent(),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey(ProfileLoadingContent.keyName)),
      findsOneWidget,
    );
    expect(find.byType(ExerciseCalendarCard), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
