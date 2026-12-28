import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:archipelago/src/features/profile/data/statistics_service.dart';
import '../../support/mock_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final api = MockApi();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    api.reset();
  });

  test("the profile's word counts are asked of word cards only", () async {
    await StatisticsService.getLanguageSummaryStats(userId: 7);
    await StatisticsService.getLanguageSummaryStats(userId: 8, usePublicEndpoint: true);
    expect(api.filtersTo('/summary').map((filter) => filter['card_kinds']), ['words', 'words']);
  });
}
