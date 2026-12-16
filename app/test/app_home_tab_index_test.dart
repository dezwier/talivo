import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/app_home_tab_index.dart';

void main() {
  test('Tabs are Cards / Learn / Profile (the Course is Learn in Theory mode)', () {
    expect(AppHomeTabIndex.cards, 0);
    expect(AppHomeTabIndex.learn, 1);
    expect(AppHomeTabIndex.profile, 2);
    expect(AppHomeTabIndex.count, 3);
  });

  test('Out-of-range indices fall back to Cards', () {
    expect(AppHomeTabIndex.clamp(0), AppHomeTabIndex.cards);
    expect(AppHomeTabIndex.clamp(1), AppHomeTabIndex.learn);
    expect(AppHomeTabIndex.clamp(2), AppHomeTabIndex.profile);
    expect(AppHomeTabIndex.clamp(3), AppHomeTabIndex.cards);
    expect(AppHomeTabIndex.clamp(-1), AppHomeTabIndex.cards);
  });
}
