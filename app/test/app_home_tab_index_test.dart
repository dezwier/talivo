import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/app_home_tab_index.dart';

void main() {
  test('Tabs are Cards / Learn / Course / Profile', () {
    expect(AppHomeTabIndex.cards, 0);
    expect(AppHomeTabIndex.learn, 1);
    expect(AppHomeTabIndex.course, 2);
    expect(AppHomeTabIndex.profile, 3);
    expect(AppHomeTabIndex.count, 4);
  });

  test('Out-of-range indices fall back to Cards', () {
    expect(AppHomeTabIndex.clamp(0), AppHomeTabIndex.cards);
    expect(AppHomeTabIndex.clamp(1), AppHomeTabIndex.learn);
    expect(AppHomeTabIndex.clamp(3), AppHomeTabIndex.profile);
    expect(AppHomeTabIndex.clamp(4), AppHomeTabIndex.cards);
    expect(AppHomeTabIndex.clamp(-1), AppHomeTabIndex.cards);
  });
}
