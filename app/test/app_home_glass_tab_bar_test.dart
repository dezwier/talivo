import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:archipelago/src/common_widgets/apple_glass.dart';
import 'package:archipelago/src/app_home_glass_tab_bar.dart';

void main() {
  tearDown(() => AppleGlass.debugNativeGlass = null);

  // The home Scaffold extends its body under the bar exactly when this is true.
  testWidgets(
      'on iOS 26 the home bar is Apple\'s glass bar, floating over the content',
      (tester) async {
    AppleGlass.debugNativeGlass = true;
    expect(AppHomeGlassTabBar.isUsed, isTrue);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets(
      'below iOS 26 the home bar is the Cupertino bar, below the content',
      (tester) async {
    AppleGlass.debugNativeGlass = false;
    expect(AppHomeGlassTabBar.isUsed, isFalse);
  }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

  testWidgets('elsewhere the home bar is the Material bar, below the content',
      (tester) async {
    AppleGlass.debugNativeGlass = true;
    expect(AppHomeGlassTabBar.isUsed, isFalse);
  }, variant: TargetPlatformVariant.only(TargetPlatform.android));

  test(
      'Profile shows the user\'s avatar once it is drawn, the person symbol until then',
      () {
    final avatar = Uint8List.fromList([1, 2, 3]);
    final drawn = AppHomeGlassTabBar.profileItem(
        label: 'Profile', avatar: avatar, avatarId: 'a07');
    expect(drawn.imageAsset!.imageData, same(avatar));
    expect(drawn.imageAsset!.assetPath, 'avatar/a07.png',
        reason: 'the name tells the bar a new avatar is a new image');
    expect(drawn.icon, isNull);
    expect(drawn.label, 'Profile');

    final notYet = AppHomeGlassTabBar.profileItem(
        label: 'Profile', avatar: null, avatarId: null);
    expect(notYet.imageAsset, isNull);
    expect([notYet.icon!.name, notYet.activeIcon!.name],
        ['person', 'person.fill']);
  });
}
