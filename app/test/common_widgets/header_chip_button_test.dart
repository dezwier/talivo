import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/header_chip_button.dart';

void main() {
  testWidgets('labeled chip shows icon and text', (tester) async {
    var pressed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HeaderChipButton(
            icon: Icons.filter_list,
            label: 'Filters',
            onPressed: () => pressed = true,
          ),
        ),
      ),
    );

    expect(find.text('Filters'), findsOneWidget);
    expect(find.byIcon(Icons.filter_list), findsOneWidget);

    await tester.tap(find.text('Filters'));
    expect(pressed, isTrue);
  });

  testWidgets('icon-only chip has no label', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HeaderChipButton(
            icon: Icons.close_rounded,
            onPressed: () {},
            tooltip: 'Close',
            size: HeaderChipButton.defaultSize,
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    expect(find.byType(Text), findsNothing);
  });
}
