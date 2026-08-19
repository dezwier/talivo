import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/app_home_tab_index.dart';

void main() {
  test('Guide sits between Learn and Chat', () {
    expect(AppHomeTabIndex.create, 0);
    expect(AppHomeTabIndex.cards, 1);
    expect(AppHomeTabIndex.learn, 2);
    expect(AppHomeTabIndex.guide, 3);
    expect(AppHomeTabIndex.chat, 4);
    expect(AppHomeTabIndex.profile, 5);
    expect(AppHomeTabIndex.count, 6);
    expect(AppHomeTabIndex.guide, AppHomeTabIndex.learn + 1);
    expect(AppHomeTabIndex.chat, AppHomeTabIndex.guide + 1);
  });
}
