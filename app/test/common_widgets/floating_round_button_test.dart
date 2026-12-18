import 'package:cupertino_native_better/cupertino_native_better.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/apple_glass.dart';
import 'package:archipelago/src/common_widgets/floating_round_button.dart';

void main() {
  tearDown(() => AppleGlass.debugNativeGlass = null);

  Future<void> pump(WidgetTester tester, Widget button) async {
    await tester.pumpWidget(MaterialApp(
      theme:
          ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal)),
      home: Scaffold(body: Center(child: button)),
    ));
    // Apple's controls run timers for up to 500 ms after they start (cupertino_native_better).
    await tester.pump(const Duration(milliseconds: 600));
  }

  group('on iOS 26', () {
    final ios = TargetPlatformVariant.only(TargetPlatform.iOS);
    setUp(() => AppleGlass.debugNativeGlass = true);

    testWidgets('a button is Apple\'s glass circle with its SF Symbol',
        (tester) async {
      var pressed = 0;
      await pump(
          tester,
          FloatingRoundButton(
              symbol: 'line.3.horizontal.decrease',
              icon: Icons.filter_list,
              tooltip: 'Filter',
              onPressed: () => pressed++));
      final glass = tester.widget<CNButton>(find.byType(CNButton));
      expect(glass.config.style, CNButtonStyle.glass);
      expect(glass.icon!.name, 'line.3.horizontal.decrease');
      expect(glass.semanticLabel, 'Filter');
      expect(tester.getSize(find.byType(FloatingRoundButton)),
          const Size.square(FloatingRoundButton.size));
      glass.onPressed!();
      expect(pressed, 1);
    }, variant: ios);

    testWidgets(
        'the main action is prominent glass in the primary colour, larger',
        (tester) async {
      await pump(
          tester,
          FloatingRoundButton(
              symbol: 'plus',
              icon: Icons.add,
              prominent: true,
              onPressed: () {}));
      final glass = tester.widget<CNButton>(find.byType(CNButton));
      expect(glass.config.style, CNButtonStyle.prominentGlass);
      final context = tester.element(find.byType(FloatingRoundButton));
      expect(glass.tint, Theme.of(context).colorScheme.primary);
      expect(tester.getSize(find.byType(FloatingRoundButton)),
          const Size.square(FloatingRoundButton.prominentSize));
    }, variant: ios);
  });

  testWidgets('on Android a button is a round surface with its Material icon',
      (tester) async {
    AppleGlass.debugNativeGlass = true;
    var pressed = 0;
    await pump(
        tester,
        FloatingRoundButton(
            symbol: 'line.3.horizontal.decrease',
            icon: Icons.filter_list,
            tooltip: 'Filter',
            onPressed: () => pressed++));
    expect(find.byType(CNButton), findsNothing);
    final material = tester.widget<Material>(find
        .descendant(
            of: find.byType(FloatingRoundButton),
            matching: find.byType(Material))
        .first);
    expect(material.shape, isA<CircleBorder>());
    final context = tester.element(find.byType(FloatingRoundButton));
    expect(material.color, Theme.of(context).colorScheme.surface);
    expect(tester.getSize(find.byType(FloatingRoundButton)),
        const Size.square(FloatingRoundButton.size));
    await tester.tap(find.byIcon(Icons.filter_list));
    expect(pressed, 1);
    expect(find.byTooltip('Filter'), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets(
      'on Android the main action is a larger circle in the primary colour',
      (tester) async {
    await pump(
        tester,
        FloatingRoundButton(
            symbol: 'plus',
            icon: Icons.add,
            prominent: true,
            onPressed: () {}));
    final material = tester.widget<Material>(find
        .descendant(
            of: find.byType(FloatingRoundButton),
            matching: find.byType(Material))
        .first);
    final context = tester.element(find.byType(FloatingRoundButton));
    expect(material.color, Theme.of(context).colorScheme.primary);
    expect(tester.getSize(find.byType(FloatingRoundButton)),
        const Size.square(FloatingRoundButton.prominentSize));
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  testWidgets('below iOS 26 the iPhone gets the drawn circle too',
      (tester) async {
    AppleGlass.debugNativeGlass = false;
    await pump(tester,
        FloatingRoundButton(symbol: 'plus', icon: Icons.add, onPressed: () {}));
    expect(find.byType(CNButton), findsNothing);
    expect(find.byIcon(Icons.add), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
}
