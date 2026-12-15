import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';
import '../support/pump_app.dart';

void main() {
  testWidgets('long inline badge wraps and stays inside the viewport',
      (tester) async {
    setTestViewSize(tester, const Size(320, 640));

    const notice =
        'This article is scheduled to be written. Come back in a few days.';

    await pumpLocalizedApp(
      tester,
      const Align(
        alignment: Alignment.centerLeft,
        child: _AnchorButton(message: notice),
      ),
    );

    await tester.tap(find.text('Tip'));
    await tester.pump();
    await tester.pump();

    final badge = tester.getRect(find.byKey(AppSnackbar.inlineBadgeKey));
    expect(badge.left, greaterThanOrEqualTo(8 - 0.5));
    expect(badge.right, lessThanOrEqualTo(320 - 8 + 0.5));
    expect(badge.top, greaterThanOrEqualTo(0));
    expect(badge.bottom, lessThanOrEqualTo(640));
    expect(badge.width, lessThanOrEqualTo(320 - 16 + 0.5));
    expect(find.text(notice), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('long inline badge stays on-screen near the right edge',
      (tester) async {
    setTestViewSize(tester, const Size(320, 640));

    const notice =
        'This article is scheduled to be written. Come back in a few days.';

    await pumpLocalizedApp(
      tester,
      const Align(
        alignment: Alignment.centerRight,
        child: _AnchorButton(message: notice, preferBelow: true),
      ),
    );

    await tester.tap(find.text('Tip'));
    await tester.pump();
    await tester.pump();

    final badge = tester.getRect(find.byKey(AppSnackbar.inlineBadgeKey));
    expect(badge.left, greaterThanOrEqualTo(8 - 0.5));
    expect(badge.right, lessThanOrEqualTo(320 - 8 + 0.5));
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('toast floats above the tab bar, centred and content-sized',
      (tester) async {
    setTestViewSize(tester, const Size(400, 800));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => AppSnackbar.showSuccess(context, 'Saved'),
              child: const Text('Go'),
            ),
          ),
          bottomNavigationBar: const AppSnackbarBottomObstruction(
            child: SizedBox(height: 70, child: ColoredBox(color: Colors.grey)),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();

    final toast = tester.getRect(find.byKey(AppSnackbarToast.toastKey));
    expect(toast.bottom, closeTo(800 - 70 - AppSnackbarToast.gap, 0.5));
    expect(toast.center.dx, closeTo(200, 0.5));
    expect(toast.width, lessThan(200));
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);

    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.byKey(AppSnackbarToast.toastKey), findsNothing);
  });

  testWidgets('a new toast replaces the one on screen', (tester) async {
    await pumpLocalizedApp(
      tester,
      Builder(
        builder: (context) => Column(
          children: [
            TextButton(
              onPressed: () => AppSnackbar.showNeutral(context, 'First'),
              child: const Text('One'),
            ),
            TextButton(
              onPressed: () => AppSnackbar.showError(context, 'Second'),
              child: const Text('Two'),
            ),
          ],
        ),
      ),
    );

    await tester.tap(find.text('One'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Two'));
    await tester.pumpAndSettle();

    expect(find.text('First'), findsNothing);
    expect(find.text('Second'), findsOneWidget);
    expect(find.byKey(AppSnackbarToast.toastKey), findsOneWidget);

    await tester.tap(find.text('Second'));
    await tester.pumpAndSettle();
    expect(find.text('Second'), findsNothing);
  });
}

class _AnchorButton extends StatelessWidget {
  const _AnchorButton({
    required this.message,
    this.preferBelow = false,
  });

  final String message;
  final bool preferBelow;

  @override
  Widget build(BuildContext context) {
    return AppSnackbarAnchor(
      child: Builder(
        builder: (buttonContext) {
          return TextButton(
            onPressed: () => AppSnackbar.showNeutralAt(
              buttonContext,
              message: message,
              preferBelow: preferBelow,
            ),
            child: const Text('Tip'),
          );
        },
      ),
    );
  }
}
