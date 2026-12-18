import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:archipelago/src/common_widgets/filter_sheet/filter_sheet.dart';
import 'package:archipelago/src/features/shared/providers/auth_provider.dart';
import '../support/pump_app.dart';
import '../support/filter_fixtures.dart';

Widget _sheet({int? filtered, int? total}) => localizedApp(
      ChangeNotifierProvider(
        create: (_) => AuthProvider(),
        child: Scaffold(
          body: FilterSheet(
            filterState: StubFilterState(),
            onApplyFilters: ({
              Set<int>? topicIds,
              bool? showLemmasWithoutTopic,
              Set<String>? learningStatus,
              Set<String>? cardKinds,
              Set<String>? wordTypes,
            }) {},
            topics: const [],
            userId: 1,
            appliedCountFiltered: filtered,
            appliedCountTotal: total,
          ),
        ),
      ),
      scaffold: false,
    );

void main() {
  testWidgets('the close button stays at the right edge when the count shows',
      (tester) async {
    // Wide enough that the count is shorter than the room next to it.
    setTestViewSize(tester, const Size(800, 800));
    await tester.pumpWidget(_sheet());
    await tester.pumpAndSettle();
    final withoutCount = tester.getTopRight(find.byIcon(Icons.close)).dx;

    await tester.pumpWidget(_sheet(filtered: 100, total: 641));
    await tester.pumpAndSettle();
    expect(find.text('100 from 641'), findsOneWidget);
    final withCount = tester.getTopRight(find.byIcon(Icons.close)).dx;

    expect(withCount, withoutCount);
    expect(withCount, greaterThan(800 - 40));
  });
}
