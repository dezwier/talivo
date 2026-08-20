import 'package:flutter_test/flutter_test.dart';
import 'package:archipelago/src/app_home_tab_index.dart';

void main() {
  test('Course tab index sits between Cards and Talks', () {
    expect(AppHomeTabIndex.cards, 0);
    expect(AppHomeTabIndex.guide, 1);
    expect(AppHomeTabIndex.chat, 2);
    expect(AppHomeTabIndex.profile, 3);
    expect(AppHomeTabIndex.count, 4);
    expect(AppHomeTabIndex.chat, AppHomeTabIndex.guide + 1);
    expect(AppHomeTabIndex.profile, AppHomeTabIndex.chat + 1);
  });
}
