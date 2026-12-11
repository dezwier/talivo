import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/app_home_tab_index.dart';

void main() {
  test('Tabs are Cards / Course / Profile', () {
    expect(AppHomeTabIndex.cards, 0);
    expect(AppHomeTabIndex.guide, 1);
    expect(AppHomeTabIndex.profile, 2);
    expect(AppHomeTabIndex.count, 3);
    expect(AppHomeTabIndex.profile, AppHomeTabIndex.guide + 1);
  });

  test('Out-of-range indices fall back to Cards', () {
    expect(AppHomeTabIndex.clamp(0), AppHomeTabIndex.cards);
    expect(AppHomeTabIndex.clamp(2), AppHomeTabIndex.profile);
    expect(AppHomeTabIndex.clamp(3), AppHomeTabIndex.cards);
    expect(AppHomeTabIndex.clamp(-1), AppHomeTabIndex.cards);
  });
}
