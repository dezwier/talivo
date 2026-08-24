import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/app_snackbar.dart';

void main() {
  testWidgets('long inline badge wraps and stays inside the viewport',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const notice =
        'This article is scheduled to be written. Come back in a few days.';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.centerLeft,
            child: _AnchorButton(message: notice),
          ),
        ),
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
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const notice =
        'This article is scheduled to be written. Come back in a few days.';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.centerRight,
            child: _AnchorButton(message: notice, preferBelow: true),
          ),
        ),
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
