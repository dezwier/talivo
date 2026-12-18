import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/app_home_glass_tab_bar.dart';

void main() {
  // The home Scaffold extends its body under the bar exactly when this is true.
  testWidgets('on iOS the home bar is Apple\'s, floating over the content',
      (tester) async {
    expect(AppHomeGlassTabBar.isUsed, isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('elsewhere the home bar is the Material bar, below the content',
      (tester) async {
    expect(AppHomeGlassTabBar.isUsed, isFalse);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));
}
