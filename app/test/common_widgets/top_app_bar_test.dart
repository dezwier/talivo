import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/apple_glass.dart';
import 'package:archipelago/src/common_widgets/top_app_bar.dart';
import 'package:archipelago/src/common_widgets/top_edge_fade.dart';
import '../support/pump_app.dart';

void main() {
  Future<Color?> barColourAfterScroll(WidgetTester tester, {required bool glass, required Brightness brightness}) async {
    final theme = ThemeData(useMaterial3: true, brightness: brightness);
    final list = ListView(children: [for (var i = 0; i < 30; i++) SizedBox(height: 60, child: Text('row $i'))]);
    await pumpLocalizedApp(
      tester,
      Theme(
        data: theme,
        child: Scaffold(
          appBar: const TopAppBar(title: 'Cards'),
          body: glass ? TopEdgeFade(child: list) : list,
        ),
      ),
      scaffold: false,
    );
    await tester.drag(find.byType(ListView), const Offset(0, -200));
    await tester.pumpAndSettle();
    final material = tester.widget<Material>(
        find.descendant(of: find.byType(AppBar), matching: find.byType(Material)).first);
    return material.color;
  }

  for (final brightness in Brightness.values) {
    testWidgets('the bar is the page colour, toned once content scrolls under ($brightness)', (tester) async {
      final colour = await barColourAfterScroll(tester, glass: false, brightness: brightness);
      final theme = ThemeData(useMaterial3: true, brightness: brightness);
      expect(colour, theme.colorScheme.surfaceContainer);
      expect(colour, isNot(theme.scaffoldBackgroundColor));
    });
  }

  testWidgets('on Apple glass the bar stays the page colour and the content fades under it', (tester) async {
    AppleGlass.debugNativeGlass = true;
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() {
      AppleGlass.debugNativeGlass = null;
      debugDefaultTargetPlatformOverride = null;
    });
    final colour = await barColourAfterScroll(tester, glass: true, brightness: Brightness.light);
    debugDefaultTargetPlatformOverride = null;
    expect(colour, ThemeData(useMaterial3: true).scaffoldBackgroundColor);
    expect(find.byKey(const ValueKey<String>(TopEdgeFade.fadeKey)), findsOneWidget);
  });
}
