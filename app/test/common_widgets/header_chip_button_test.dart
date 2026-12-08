import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/header_chip_button.dart';
import '../support/pump_app.dart';

void main() {
  testWidgets('labeled chip shows icon and text', (tester) async {
    var pressed = false;
    await pumpLocalizedApp(
      tester,
      HeaderChipButton(
        icon: Icons.filter_list,
        label: 'Filters',
        onPressed: () => pressed = true,
      ),
    );

    expect(find.text('Filters'), findsOneWidget);
    expect(find.byIcon(Icons.filter_list), findsOneWidget);

    await tester.tap(find.text('Filters'));
    expect(pressed, isTrue);
  });

  testWidgets('icon-only chip has no label', (tester) async {
    await pumpLocalizedApp(
      tester,
      HeaderChipButton(
        icon: Icons.close_rounded,
        onPressed: () {},
        tooltip: 'Close',
        size: HeaderChipButton.defaultSize,
      ),
    );

    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    expect(find.byType(Text), findsNothing);
  });
}
