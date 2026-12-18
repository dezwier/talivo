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

  test(
      'tab icons take Apple\'s own size on the glass bar, 24 pt on the fallback bar',
      () {
    // Size 0 sends the symbol without a size, so UIKit sizes it as in native apps; the
    // Cupertino bar drawn in Flutter (below iOS 26) needs a real size.
    expect(AppHomeGlassTabBar.symbolSize(nativeGlass: true), 0);
    expect(AppHomeGlassTabBar.symbolSize(nativeGlass: false), 24);
  });
}
