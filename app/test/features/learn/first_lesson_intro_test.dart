import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/features/learn/presentation/widgets/common/first_lesson_intro.dart';
import 'package:archipelago/src/l10n/generated/app_localizations.dart';
import '../../support/pump_app.dart';

void main() {
  testWidgets('the first lesson says what is coming', (tester) async {
    await pumpLocalizedApp(tester, const FirstLessonIntro());
    await tester.pumpAndSettle();
    final l10n =
        AppLocalizations.of(tester.element(find.byType(FirstLessonIntro)))!;
    expect(find.text(l10n.learnFirstLessonIntro), findsOneWidget);
  });
}
