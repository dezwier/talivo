import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/learning_language_popup.dart';
import 'package:archipelago/src/features/shared/domain/language.dart';

import '../support/pump_app.dart';

Future<void> _pumpAt(WidgetTester tester, double value) async {
  await pumpLocalizedApp(
    tester,
    LearningLanguagePopup(
      animation: AlwaysStoppedAnimation<double>(value),
      anchor: const Rect.fromLTWH(20, 760, 60, 50),
      items: [
        Language(code: 'it', name: 'Italian', hasGender: true, hasMultipleArticles: false),
      ],
      selectedCode: 'it',
    ),
    size: const Size(402, 874),
  );
  await tester.pump();
}

void main() {
  testWidgets('open, the screen behind the picker is blurred', (tester) async {
    await _pumpAt(tester, 1);

    expect(find.byType(BackdropFilter), findsOneWidget);
  });

  testWidgets('nearly closed, there is no blur: a faint one outlines Apple\'s bar in black',
      (tester) async {
    await _pumpAt(tester, 0.03);

    expect(find.byType(BackdropFilter), findsNothing,
        reason: 'a blur of a radius under 2 over the native tab bar flashes a dark line');
    expect(find.byType(ColoredBox), findsWidgets, reason: 'the dimming still fades out');
  });
}
